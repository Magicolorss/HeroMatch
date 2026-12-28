#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
./build.sh --verify
version=$(cat VERSION)
name="HeroMatch-$version-macOS-universal"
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
python3 -B - "$root/distribution.xml" "$version" <<'PYCONFIG'
import sys
import xml.etree.ElementTree as ET

path, version = sys.argv[1:]
tree = ET.parse(path)
root = tree.getroot()
root.find('options').set('hostArchitectures', 'x86_64,arm64')
title = ET.Element('title')
title.text = f'HeroMatch {version} for DaVinci Resolve'
root.insert(0, title)
allowed = ET.SubElement(ET.SubElement(root, 'volume-check'), 'allowed-os-versions')
ET.SubElement(allowed, 'os-version', min='13.0')
tree.write(path, encoding='utf-8', xml_declaration=True)
PYCONFIG

pkg="$root/$name.pkg"
productbuild --distribution "$root/distribution.xml" --package-path "$root" "$pkg"
# Check the actual installer, including both architectures and all three menu items.
pkgutil --expand-full "$pkg" "$root/inspect"
diff -rq "$root/payload" "$root/inspect/OFX.pkg/Payload"
diff -rq "$root/lua" "$root/inspect/Group.pkg/Payload"
for bundle in "$root/inspect/OFX.pkg/Payload/"*.ofx.bundle; do
  codesign --verify --all-architectures --strict "$bundle"
  lipo "$bundle"/Contents/MacOS/*.ofx -verify_arch arm64 x86_64
done
grep -q 'hostArchitectures="x86_64,arm64"' "$root/inspect/Distribution"
grep -q '<os-version min="13.0"' "$root/inspect/Distribution"
grep 'install-location' "$root"/inspect/*/PackageInfo
mv "$pkg" "dist/$name.pkg"
shasum -a 256 "dist/$name.pkg" HeroMatch.lua "HeroMatch Scan.lua" "$root/lua/HeroMatch Scan 3.lua"
