fn main() {
    // Embed a manifest, to check that the external one overrides it.
    println!("cargo:rustc-link-arg-bins=/MANIFEST:EMBED");
}
