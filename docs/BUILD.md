# Building LegacyMD

The reference build uses Linux, meow 3.0.0-stable, its iOS cross-toolchain and headers, the iPhoneOS 8.1 SDK, ldid, and Rust with Cargo and rust-src. The SDK and toolchains are external to this repository. The checks use Bash, GNU binutils, tar, Python 3.11+ and a host Rust toolchain.

Run these commands at the repository root.

```sh
meow doctor
python3 tests/check_source.py
cargo test --locked --offline --manifest-path modules/rs/rust/Cargo.toml
meow build
scripts/check-package.sh
```

The build produces `build/org.sasa.legacymd_0.9.9_iphoneos-arm.deb`. The package check inspects the actual DEB. It verifies control metadata, payload checksums, installed binaries, signatures and slices. The iOS-specific [AutoInk regression test](../tests/AutoInk.m) requires UIKit and runs separately on a device.

For a public release, build from a fresh export with `RUSTFLAGS="--remap-path-prefix=$HOME=/build" meow build --no-cache` to avoid embedding a developer home directory in Rust diagnostics. Verify the resulting files with `strings` before uploading.

## Compatibility

The deployment target is 8.0. The package requires exactly iOS 8.4.1 because the hooks use its private UIKit and SpringBoard interfaces. Both armv7 and arm64 Rust builds can warn that rustc targets iOS 10.0. The final Mach-O checks cover metadata and signing. They cannot establish runtime compatibility. The iPhone 4s is the tested armv7 device. Treat arm64 as experimental.

## Assets

All icon packs, fonts and the Monet lookup table are in the tree. A normal build needs no icon downloads. The optional [LineageOS renderer](../home/iconpack/render.py) uses Python 3, rsvg-convert and the bundled vector sources. The [Solid Glass importer](../home/iconpack/import-solid-glass.sh) accepts a directory containing `theme18.deb` and `theme27.deb`. Without a directory it retrieves the pinned upstream releases. It validates their hashes before extraction. See [NOTICE](../NOTICE) for attribution.

## Release checklist

1. Match the version in `meow.toml`, the preferences bundle, the bootstrap message and README.
2. Build from a clean Git export and run the checks above. Check the release package for local toolchain paths.
3. On a test phone, confirm `legacymdctl status` after SpringBoard restarts. Check Settings contrast, switch between the two Home screens, move a shortcut onto the clock, restore it, then test Quick Settings, Recents, lock screen and volume controls.
4. Attach the DEB and its SHA-256 checksum to the release. Keep private device logs and preferences out of release attachments.
