#!/bin/bash
# Import artwork only from the verified rootful releases, never install their packages.
set -euo pipefail
out="$(cd "$(dirname "$0")"/../../resources/home && pwd)"
tmp="$(mktemp -d)"
trap 'rm -r "$tmp"' EXIT
for ver in 18 27; do
    if [[ -n ${1:-} ]]; then
        cp "$1/theme$ver.deb" "$tmp/package"
    else
        curl -fLsS "https://github.com/iVintageLover/Solid-Glass/releases/download/v27.1/Solid.Glass.$ver.Rootful.deb" -o "$tmp/package"
    fi
    hash=e67b458f0069a1f9f3b52da3a576d04c81d00b3136fafb67f8b4803c5218fd00
    theme="18 Light.theme"
    if [[ $ver == 27 ]]; then
        hash=007f2250426f803c700af44d325322e5f59d6e5f3da99580749c43f53e0f8403
        theme="Light.theme"
    fi
    echo "$hash  $tmp/package" | sha256sum -c -
    mkdir -p "$tmp/$ver" "$out/ios$ver"
    ar p "$tmp/package" "$(ar t "$tmp/package" | grep '^data\.tar')" | bsdtar -xf - -C "$tmp/$ver" --include '*.png'
    if [[ $ver == 27 ]]; then
        cp "$tmp/$ver/Library/Themes/$theme/Bundles/com.apple.mobileicons.framework/AppIconMask@3x~iphone.png" "$out/ios27-mask.png"
    fi
    for file in "$tmp/$ver/Library/Themes/$theme/IconBundles/"*.png; do
        name="$(basename "$file" .png)"
        name="${name/-large/}"
        if [[ $name == ClockIconBackgroundSquare ]]; then name=com.apple.mobiletimer; fi
        [[ $name =~ ^[a-zA-Z0-9._-]+$ ]] || exit 1
        cp "$file" "$out/ios$ver/$name.png"
    done
done
