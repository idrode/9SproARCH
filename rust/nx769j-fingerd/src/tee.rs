//! The Goodix trusted app in QTEE, through libqcomtee: load it and send it commands.

use libc::{c_char, c_int, c_ulong, c_void};
use std::io;
use std::ptr;

#[repr(C)]
struct Object {
    _opaque: [u8; 0],
}
type Obj = *mut Object;

#[repr(C)]
#[derive(Clone, Copy)]
struct Ubuf {
    addr: *mut c_void,
    size: usize,
}

#[repr(C)]
union Value {
    ubuf: Ubuf,
    object: Obj,
}

#[repr(C)]
struct Param {
    attr: u64,
    v: Value,
}

const UBUF_INPUT: u64 = 8;
const UBUF_OUTPUT: u64 = 9;
const OBJREF_INPUT: u64 = 11;
const OBJREF_OUTPUT: u64 = 12;

type TeeCall = unsafe extern "C" fn(c_int, c_ulong, ...) -> c_int;

#[link(name = "qcomtee", kind = "static")]
unsafe extern "C" {
    fn qcomtee_object_root_init(dev: *const c_char, call: TeeCall, release: extern "C" fn(*mut c_void), arg: *mut c_void) -> Obj;
    fn qcomtee_object_credentials_init(root: Obj, out: *mut Obj) -> c_int;
    fn qcomtee_object_invoke(obj: Obj, op: u32, params: *mut Param, n: c_int, result: *mut u32) -> c_int;
    fn qcomtee_object_process_one(root: Obj) -> c_int;
    fn qcomtee_object_refs_dec(obj: Obj);
    fn qcomtee_memory_object_alloc(size: usize, root: Obj, out: *mut Obj) -> c_int;
    fn qcomtee_memory_object_addr(obj: Obj) -> *mut c_void;
    fn qcomtee_memory_object_release(obj: Obj);
}
#[link(name = "cbor")]
unsafe extern "C" {}

fn inp(b: &[u8]) -> Param {
    Param { attr: UBUF_INPUT, v: Value { ubuf: Ubuf { addr: b.as_ptr() as *mut c_void, size: b.len() } } }
}
fn outp(b: &mut [u8]) -> Param {
    Param { attr: UBUF_OUTPUT, v: Value { ubuf: Ubuf { addr: b.as_mut_ptr().cast(), size: b.len() } } }
}
fn obj_in(o: Obj) -> Param {
    Param { attr: OBJREF_INPUT, v: Value { object: o } }
}
fn obj_out() -> Param {
    Param { attr: OBJREF_OUTPUT, v: Value { object: ptr::null_mut() } }
}

fn err(what: impl Into<String>) -> io::Error {
    io::Error::other(what.into())
}

fn invoke(obj: Obj, op: u32, params: &mut [Param], what: &str) -> io::Result<()> {
    let mut result = 0u32;
    // SAFETY: every parameter points to memory that outlives the call.
    let r = unsafe { qcomtee_object_invoke(obj, op, params.as_mut_ptr(), params.len() as c_int, &mut result) };
    match (r, result) {
        (0, 0) => Ok(()),
        (0, n) => Err(err(format!("{what}: QTEE result {n}"))),
        _ => Err(err(format!("{what}: could not reach QTEE"))),
    }
}

extern "C" fn root_released(_: *mut c_void) {}

struct SendObj(Obj);
unsafe impl Send for SendObj {}

const PAYLOAD: usize = 1 << 20;
const COMPAT_APP_LOADER: u32 = 122;

/// The loaded app. There is one per process; it goes away with it.
pub struct App {
    app: Obj,
    payload: Obj,
    token: u32,
    pub hmac: Option<[u8; 256]>,
}
// SAFETY: only used behind the daemon's mutex.
unsafe impl Send for App {}

impl App {
    pub fn load(image: &str) -> io::Result<App> {
        let elf = std::fs::read(image).map_err(|e| err(format!("{image}: {e}")))?;
        unsafe {
            let root = qcomtee_object_root_init(c"/dev/tee0".as_ptr(), libc::ioctl, root_released, ptr::null_mut());
            if root.is_null() {
                return Err(err("/dev/tee0: no root object"));
            }
            // Serves QTEE's requests on our objects (releases) for as long as we live.
            let r = SendObj(root);
            std::thread::spawn(move || {
                let r = r;
                while qcomtee_object_process_one(r.0) == 0 {}
                eprintln!("the QTEE request thread ended");
            });

            let mut creds = ptr::null_mut();
            if qcomtee_object_credentials_init(root, &mut creds) != 0 {
                return Err(err("no credentials object"));
            }
            let mut p = [obj_in(creds), obj_out()];
            invoke(root, 2, &mut p, "register as client")?;
            let env = p[1].v.object;

            let uid = COMPAT_APP_LOADER.to_ne_bytes();
            let mut p = [inp(&uid), obj_out()];
            invoke(env, 0, &mut p, "open the app loader")?;
            let loader = p[1].v.object;

            let mut mo = ptr::null_mut();
            if qcomtee_memory_object_alloc(elf.len(), root, &mut mo) != 0 {
                return Err(err("no memory object for the app"));
            }
            ptr::copy_nonoverlapping(elf.as_ptr(), qcomtee_memory_object_addr(mo).cast(), elf.len());
            let mut p = [inp(b"goodixfp"), obj_in(mo), obj_out()];
            let r = invoke(loader, 0, &mut p, "load goodixfp");
            qcomtee_memory_object_release(mo);
            r?;
            let app = p[2].v.object;

            // Only once the app is loaded: before that keymaster refuses.
            let hmac = keymaster_hmac(loader).map_err(|e| eprintln!("{e}")).ok();

            let mut payload = ptr::null_mut();
            if qcomtee_memory_object_alloc(PAYLOAD, root, &mut payload) != 0 {
                return Err(err("no memory object for the commands"));
            }
            Ok(App { app, payload, token: 0, hmac })
        }
    }

    /// Sends one command and leaves the reply in `cmd`. Ok(status of the app's dispatcher).
    pub fn send(&mut self, cmd: &mut [u8]) -> io::Result<u32> {
        assert!(cmd.len() <= PAYLOAD - 0x8000);
        let mut req = [0u8; 64];
        let rsp = [0u8; 64];
        let (mut req_out, mut rsp_out) = ([0u8; 64], [0u8; 64]);
        // QTEE writes the address of the payload at offset 0 of the request.
        let offsets = [0u8; 16];
        let is64 = 1u32.to_ne_bytes();
        self.token += 1;
        let secs = std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map_or(0, |d| d.as_secs());
        req[8..12].copy_from_slice(&(cmd.len() as u32).to_ne_bytes());
        req[12..16].copy_from_slice(&self.token.to_ne_bytes());
        req[16..24].copy_from_slice(&(secs * 1000).to_ne_bytes());
        // req[24..28] = 0: the app's own log stays off.
        unsafe {
            let pl = qcomtee_memory_object_addr(self.payload) as *mut u8;
            ptr::copy_nonoverlapping(cmd.as_ptr(), pl, cmd.len());
            ptr::write_bytes(pl.add(cmd.len()), 0, 0x8000);
            let mut p = [
                inp(&req), inp(&rsp), inp(&offsets), inp(&is64), outp(&mut req_out), outp(&mut rsp_out),
                obj_in(self.payload), obj_in(ptr::null_mut()), obj_in(ptr::null_mut()), obj_in(ptr::null_mut()),
            ];
            invoke(self.app, 0, &mut p, "command")?;
            ptr::copy_nonoverlapping(pl, cmd.as_mut_ptr(), cmd.len());
        }
        Ok(u32::from_ne_bytes(rsp_out[28..32].try_into().unwrap()))
    }
}

/// The fingerprint token key, wrapped, from the keymaster inside QTEE (its command 0x205).
fn keymaster_hmac(loader: Obj) -> io::Result<[u8; 256]> {
    let mut info = [0u8; 4];
    let mut p = [inp(b"keymaster64"), outp(&mut info), obj_out()];
    invoke(loader, 2, &mut p, "look up keymaster64")?;
    let km = unsafe { p[2].v.object };
    let mut req = [0u8; 8];
    req[..4].copy_from_slice(&0x205u32.to_ne_bytes());
    req[4..].copy_from_slice(&2u32.to_ne_bytes());
    let (mut req_out, mut rsp) = ([0u8; 8], [0u8; 256]);
    let rsp_in = [0u8; 256];
    let is64 = 1u32.to_ne_bytes();
    let none = Param { attr: UBUF_INPUT, v: Value { ubuf: Ubuf { addr: ptr::null_mut(), size: 0 } } };
    let mut p = [
        inp(&req), inp(&rsp_in), none, inp(&is64), outp(&mut req_out), outp(&mut rsp),
        obj_in(ptr::null_mut()), obj_in(ptr::null_mut()), obj_in(ptr::null_mut()), obj_in(ptr::null_mut()),
    ];
    let r = invoke(km, 0, &mut p, "keymaster 0x205");
    unsafe { qcomtee_object_refs_dec(km) };
    r?;
    match i32::from_ne_bytes(rsp[..4].try_into().unwrap()) {
        0 => Ok(rsp),
        n => Err(err(format!("keymaster 0x205: status {n}"))),
    }
}
