#!/bin/bash
set -eu
cd "$(dirname "$0")"
version=$(cat VERSION)
pkg="dist/HeroMatch-$version-macOS-arm64.pkg"
for name in HeroMatch HeroMatchCharts;do
    bundle="dist/$name.ofx.bundle"
    codesign --verify --strict "$bundle"
    test "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$bundle/Contents/Info.plist")" = "$version"
done
root=$(mktemp -d "$PWD/build/stage.XXXXXX")
mkdir -p "$root/payload" "$root/lua"
ditto --norsrc --noextattr dist/HeroMatch.ofx.bundle "$root/payload/HeroMatch.ofx.bundle"
ditto --norsrc --noextattr dist/HeroMatchCharts.ofx.bundle "$root/payload/HeroMatchCharts.ofx.bundle"
cp HeroMatch.lua "$root/lua/HeroMatch Live.lua"
cp "HeroMatch Scan.lua" "$root/lua/HeroMatch Scan.lua"
# Keep both menu items standalone so Resolve need not locate or load another script.
test "$(grep -cx 'local radius=2' "HeroMatch Scan.lua")" = 1
sed 's/^local radius=2$/local radius=1/' "HeroMatch Scan.lua" > "$root/lua/HeroMatch Scan 3.lua"
grep -qx 'local radius=1' "$root/lua/HeroMatch Scan 3.lua"
pkgbuild --analyze --root "$root/payload" "$root/components.plist"
python3 -B - "$root/components.plist" <<'PYCONFIG'
import sys,plistlib
from pathlib import Path
path=Path(sys.argv[1]);items=plistlib.loads(path.read_bytes())
for item in items:
    item.update(BundleIsRelocatable=False,BundleOverwriteAction="upgrade")
path.write_bytes(plistlib.dumps(items))
PYCONFIG
pkgbuild --root "$root/payload" --install-location /Library/OFX/Plugins --identifier com.magicolors.HeroMatch.native --version "$version" --ownership recommended --component-plist "$root/components.plist" "$root/OFX.pkg"
pkgbuild --root "$root/lua" --install-location "/Library/Application Support/Blackmagic Design/DaVinci Resolve/Fusion/Scripts/Utility" --identifier com.magicolors.HeroMatch.group --version "$version" --ownership recommended "$root/Group.pkg"
productbuild --synthesize --package "$root/OFX.pkg" --package "$root/Group.pkg" "$root/distribution.xml"
sed -i '' '/<installer-gui-script /a\
    <title>HeroMatch '"$version"' for DaVinci Resolve</title>
' "$root/distribution.xml"
sed -i '' 's/hostArchitectures="x86_64,arm64"/hostArchitectures="arm64"/' "$root/distribution.xml"
productbuild --distribution "$root/distribution.xml" --package-path "$root" "$pkg"
pkgutil --expand "$pkg" "$root/inspect"
grep 'install-location' "$root"/inspect/*/PackageInfo
pkgutil --payload-files "$root/Group.pkg"
shasum -a 256 "$pkg" HeroMatch.lua "HeroMatch Scan.lua" "$root/lua/HeroMatch Scan 3.lua"
