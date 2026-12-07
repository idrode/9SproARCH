//! The bit of libpam we need: check one user's password against a service.

use libc::{c_char, c_int, c_void};
use std::ffi::{CStr, CString};
use std::ptr;

const PAM_SUCCESS: c_int = 0;
const PAM_BUF_ERR: c_int = 5;
const PAM_CONV_ERR: c_int = 19;
const PAM_PROMPT_ECHO_OFF: c_int = 1;
const PAM_PROMPT_ECHO_ON: c_int = 2;

#[repr(C)]
struct PamMessage {
    msg_style: c_int,
    msg: *const c_char,
}

#[repr(C)]
struct PamResponse {
    resp: *mut c_char,
    resp_retcode: c_int,
}

#[repr(C)]
struct PamConv {
    conv: extern "C" fn(c_int, *mut *const PamMessage, *mut *mut PamResponse, *mut c_void) -> c_int,
    appdata_ptr: *mut c_void,
}

#[link(name = "pam")]
unsafe extern "C" {
    fn pam_start(service: *const c_char, user: *const c_char, conv: *const PamConv, pamh: *mut *mut c_void) -> c_int;
    fn pam_authenticate(pamh: *mut c_void, flags: c_int) -> c_int;
    fn pam_acct_mgmt(pamh: *mut c_void, flags: c_int) -> c_int;
    fn pam_end(pamh: *mut c_void, status: c_int) -> c_int;
    fn pam_strerror(pamh: *mut c_void, errnum: c_int) -> *const c_char;
}

/// PAM_AUTH_ERR: the password is wrong.
pub const PAM_AUTH_ERR: c_int = 7;

/// Why PAM said no: its code and its own text for it.
#[derive(Debug)]
pub struct PamError {
    pub code: c_int,
    pub reason: String,
}

/// Answers every hidden or visible prompt with the password; the
/// informational messages need no answer.
extern "C" fn conv(n: c_int, msgs: *mut *const PamMessage, resp: *mut *mut PamResponse, data: *mut c_void) -> c_int {
    if n <= 0 || data.is_null() {
        return PAM_CONV_ERR;
    }
    unsafe {
        let password = data as *const c_char;
        let out = libc::calloc(n as usize, size_of::<PamResponse>()) as *mut PamResponse;
        if out.is_null() {
            return PAM_BUF_ERR;
        }
        for i in 0..n as usize {
            // Linux-PAM: msgs points to an array of pointers.
            let m = *msgs.add(i);
            if matches!((*m).msg_style, PAM_PROMPT_ECHO_OFF | PAM_PROMPT_ECHO_ON) {
                (*out.add(i)).resp = libc::strdup(password);
            }
        }
        *resp = out;
    }
    PAM_SUCCESS
}

/// Same as python-pam's authenticate(): pam_authenticate + pam_acct_mgmt.
pub fn check(service: &str, user: &str, password: &str) -> Result<(), PamError> {
    let bad = |reason: &str| PamError { code: -1, reason: reason.into() };
    let service = CString::new(service).map_err(|_| bad("bad service"))?;
    let user = CString::new(user).map_err(|_| bad("bad user"))?;
    let password = CString::new(password).map_err(|_| PamError { code: PAM_AUTH_ERR, reason: String::new() })?;
    let c = PamConv { conv, appdata_ptr: password.as_ptr() as *mut c_void };
    let mut h = ptr::null_mut();
    unsafe {
        let mut r = pam_start(service.as_ptr(), user.as_ptr(), &c, &mut h);
        if r != PAM_SUCCESS {
            return Err(bad("pam_start failed"));
        }
        r = pam_authenticate(h, 0);
        if r == PAM_SUCCESS {
            r = pam_acct_mgmt(h, 0);
        }
        let result = if r == PAM_SUCCESS {
            Ok(())
        } else {
            let msg = pam_strerror(h, r);
            let reason = if msg.is_null() { String::new() } else { CStr::from_ptr(msg).to_string_lossy().into_owned() };
            Err(PamError { code: r, reason })
        };
        pam_end(h, r);
        result
    }
}

/// True when PAM accepts the password.
pub fn authenticate(service: &str, user: &str, password: &str) -> bool {
    check(service, user, password).is_ok()
}

/// Login name of a user id.
pub fn user_name(uid: libc::uid_t) -> Option<String> {
    unsafe {
        let pw = libc::getpwuid(uid);
        if pw.is_null() {
            return None;
        }
        CStr::from_ptr((*pw).pw_name).to_str().ok().map(String::from)
    }
}

/// Login name of the real user id (getpass.getuser() falls back to this).
pub fn current_user() -> Option<String> {
    user_name(unsafe { libc::getuid() })
}
