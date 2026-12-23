// Links libtinyasr.a only when the `tinyasr` feature is on.
// Build it first (in the tinyasr checkout): cargo build --release --features c-api
// Then point YOIN_TINYASR_LIB_DIR at the folder that holds libtinyasr.a.
use std::{env, path::PathBuf};

fn main() {
    println!("cargo:rerun-if-env-changed=YOIN_TINYASR_LIB_DIR");
    println!("cargo:rerun-if-changed=build.rs");

    if env::var_os("CARGO_FEATURE_TINYASR").is_none() {
        return;
    }

    let dir = env::var("YOIN_TINYASR_LIB_DIR")
        .map(PathBuf::from)
        .unwrap_or_else(|_| {
            PathBuf::from(env::var("CARGO_MANIFEST_DIR").unwrap())
                .join("../../third_party/tinyasr/target/release")
        });

    println!("cargo:rustc-link-search=native={}", dir.display());
    println!("cargo:rustc-link-lib=static=tinyasr");

    let target_os = env::var("CARGO_CFG_TARGET_OS").unwrap_or_default();

    if target_os == "linux" || target_os == "android" {
        println!("cargo:rustc-link-lib=dylib=m");
        println!("cargo:rustc-link-lib=dylib=dl");

        if target_os == "linux" {
            println!("cargo:rustc-link-lib=dylib=pthread");
        }

        // libtinyasr.a is a Rust staticlib and carries its own copy of std.
        println!("cargo:rustc-link-arg=-Wl,--allow-multiple-definition");
    }
}
