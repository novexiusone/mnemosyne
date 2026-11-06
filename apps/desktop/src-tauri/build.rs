#[cfg(target_os = "macos")]
fn main() {
    compile_native_notifications();
    tauri_build::build()
}

#[cfg(not(target_os = "macos"))]
fn main() {
    tauri_build::build()
}

#[cfg(target_os = "macos")]
fn compile_native_notifications() {
    use std::{env, fs, path::PathBuf, process::Command};

    println!("cargo:rerun-if-changed=native/MnemosyneNotifications.swift");
    println!("cargo:rerun-if-changed=native/NotificationDelegate.m");

    let target = env::var("TARGET").expect("TARGET is required");
    let manifest =
        PathBuf::from(env::var("CARGO_MANIFEST_DIR").expect("CARGO_MANIFEST_DIR is required"));
    let out_dir = PathBuf::from(env::var("OUT_DIR").expect("OUT_DIR is required"));
    let filename = format!("mnemosyne-notifications-{target}");
    let built = out_dir.join(&filename);
    let status = Command::new("swiftc")
        .arg("-O")
        .arg(manifest.join("native/MnemosyneNotifications.swift"))
        .arg("-o")
        .arg(&built)
        .status()
        .expect("swiftc is required for macOS notifications");
    assert!(
        status.success(),
        "Failed to compile macOS notification helper"
    );

    let binary_dir = manifest.join("bin");
    fs::create_dir_all(&binary_dir).expect("Failed to create native binary directory");
    let destination = binary_dir.join(filename);
    let replace = !destination.exists()
        || fs::read(&built).expect("Failed to read compiled helper")
            != fs::read(&destination).expect("Failed to read bundled helper");
    if replace {
        fs::copy(&built, &destination).expect("Failed to update notification sidecar");
    }

    cc::Build::new()
        .file(manifest.join("native/NotificationDelegate.m"))
        .flag("-fobjc-arc")
        .compile("mnemosyne_notification_delegate");
    println!("cargo:rustc-link-lib=framework=UserNotifications");
    println!("cargo:rustc-link-lib=framework=AppKit");
}
