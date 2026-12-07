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
pub fn authenticate(service: &str, user: &str, password: &str) -> bool {
    let (Ok(service), Ok(user), Ok(password)) =
        (CString::new(service), CString::new(user), CString::new(password))
    else {
        return false;
    };
    let c = PamConv { conv, appdata_ptr: password.as_ptr() as *mut c_void };
    let mut h = ptr::null_mut();
    unsafe {
        let mut r = pam_start(service.as_ptr(), user.as_ptr(), &c, &mut h);
        if r != PAM_SUCCESS {
            return false;
        }
        r = pam_authenticate(h, 0);
        if r == PAM_SUCCESS {
            r = pam_acct_mgmt(h, 0);
        }
        pam_end(h, r);
        r == PAM_SUCCESS
    }
}

/// Login name of the real user id (getpass.getuser() falls back to this).
pub fn current_user() -> Option<String> {
    unsafe {
        let pw = libc::getpwuid(libc::getuid());
        if pw.is_null() {
            return None;
        }
        CStr::from_ptr((*pw).pw_name).to_str().ok().map(String::from)
    }
}
