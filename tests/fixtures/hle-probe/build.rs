fn main() {
    println!("cargo:rustc-link-arg-cdylib=/DELAYLOAD:rebar-probe-delayed.dll");
    println!("cargo:rustc-link-lib=delayimp");
}
