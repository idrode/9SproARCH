//! Test of the PAM conversation: pamcheck SERVICE USER PASSWORD
#[path = "../src/pam.rs"]
#[allow(dead_code)]
mod pam;
fn main() {
    let a: Vec<String> = std::env::args().collect();
    println!("{}", if pam::authenticate(&a[1], &a[2], &a[3]) { "OK" } else { "FAIL" });
}
