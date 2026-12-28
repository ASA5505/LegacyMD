#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
version=$(python3 -c 'import tomllib; print(tomllib.load(open("meow.toml","rb"))["package"]["version"])')
deb="build/org.sasa.legacymd_${version}_iphoneos-arm.deb"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
ar p "$deb" control.tar.gz | tar -xz -C "$work"
grep -Fx "Version: $version" "$work/control"
grep -Fx 'Package: org.sasa.legacymd' "$work/control"
mkdir "$work/data"
ar p "$deb" data.tar.gz | tar -xz -C "$work/data"
(
    cd "$work/data"
    md5sum --quiet -c ../md5sums
    test -x usr/bin/legacymdctl
    for binary in usr/lib/libLegacyMD.dylib Library/PreferenceBundles/LegacyMDPrefs.bundle/LegacyMDPrefs \
        Library/MobileSubstrate/DynamicLibraries/LegacyMD{Bootstrap,Home,Lock,QS,Recents,Settings,Status,Volume}.dylib
    do
        meow verify-macho "$binary" --slices armv7,arm64 --min-ios 8.0 --signed
    done
)
sha256sum "$deb"
