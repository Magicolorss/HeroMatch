#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
version=$(cat VERSION)
[[ "$version" =~ ^[0-9]+[.][0-9]+[.][0-9]+$ ]]
grep -Fq "HeroMatch Live   •   $version" HeroMatch.lua
grep -Fq "HeroMatch $version " "Quick Start.html"
build_effect(){
  local name="$1" revision="$2"
  shift 2
  local B="dist/$name.ofx.bundle"
  mkdir -p "$B"/Contents/{MacOS,Resources} build
  cp vendor/LICENSE.md "$B/Contents/Resources/OpenFX-License.txt"
  cp charts/Colour-LICENSE.txt "$B/Contents/Resources/Colour-LICENSE.txt"
  cat > "$B/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>com.magicolors.$name.OFX</string>
<key>CFBundleName</key><string>$name</string>
<key>CFBundleExecutable</key><string>$name.ofx</string>
<key>CFBundlePackageType</key><string>BNDL</string>
<key>CFBundleVersion</key><string>$revision</string>
<key>CFBundleShortVersionString</key><string>$version</string>
<key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
</dict></plist>
PLIST
  clang++ -std=c++17 -arch arm64 -mmacosx-version-min=13.0 -Wall -Wextra -Werror -O3 -fvisibility=hidden -fvisibility-inlines-hidden -Ivendor -bundle "$@" -o "$B/Contents/MacOS/$name.ofx"
  plutil -lint "$B/Contents/Info.plist"
  codesign --force --sign - --timestamp=none "$B"
  codesign --verify --strict --verbose=2 "$B"
  file "$B/Contents/MacOS/$name.ofx"
  nm -gU "$B/Contents/MacOS/$name.ofx" | grep OfxGet
}
build_effect HeroMatch 17 -DHM_MAC_PANEL -fblocks -fobjc-arc src/Plugin.cpp src/Group.mm -framework Cocoa -framework Accelerate
build_effect HeroMatchCharts 3 src/ChartPlugin.cpp
