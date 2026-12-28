"""Check release metadata and bundled resources without the iOS SDK."""
import json
import plistlib
import tomllib
from pathlib import Path

root = Path(__file__).resolve().parents[1]
package = tomllib.loads((root / "meow.toml").read_text())["package"]
version = package["version"]
info = plistlib.loads((root / "prefs/Info.plist").read_bytes())
assert version == info["CFBundleVersion"] == info["CFBundleShortVersionString"]
for path in (root / "prefs").rglob("*.plist"):
    plistlib.loads(path.read_bytes())
for name, prefix in [
    ("src/Bootstrap.m", "Core ready • "),
    ("prefs/Resources/Root.plist", "LegacyMD "),
    ("README.md", "· v"),
]:
    assert prefix + version in (root / name).read_text(), name
res = root / "resources"
roles = (res / "monet_tokens.txt").read_text().splitlines()
assert roles and len(roles) == len(set(roles))
assert (res / "monet_table.bin").stat().st_size == 4 * 360 * 2 * len(roles) * 4
for path in res.rglob("*.json"):
    json.loads(path.read_bytes())
for pack in ("lineage", "google", "ios18", "ios27"):
    icons = list((res / "home" / pack).glob("*.png"))
    assert icons, pack
    for icon in icons:
        assert icon.read_bytes().startswith(b"\x89PNG\r\n\x1a\n"), icon
    print(pack, len(icons))
print("Release", version, "validated with", len(roles), "Monet roles")
