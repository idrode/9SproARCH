// libqcomtee.a (github.com/quic/quic-teec) is not packaged: say where it is with
// QCOMTEE_LIB_DIR. Only the nx769j-fingerd binary links it.
fn main() {
    println!("cargo::rerun-if-env-changed=QCOMTEE_LIB_DIR");
    let dir = std::env::var("QCOMTEE_LIB_DIR").unwrap_or_else(|_| "/usr/local/lib".into());
    println!("cargo::rustc-link-search=native={dir}");
}
