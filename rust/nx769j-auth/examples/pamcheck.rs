//! Test of the PAM conversation: pamcheck SERVICE USER PASSWORD
fn main() {
    let a: Vec<String> = std::env::args().collect();
    match nx769j_auth::pam::check(&a[1], &a[2], &a[3]) {
        Ok(()) => println!("OK"),
        Err(e) => println!("FAIL {} {}", e.code, e.reason),
    }
}
