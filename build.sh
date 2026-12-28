#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
version=$(cat VERSION)
[[ "$version" =~ ^[0-9]+[.][0-9]+[.][0-9]+$ ]]
grep -Fq "HeroMatch Live   •   $version\"" HeroMatch.lua
grep -Fq "HeroMatch $version " "Quick Start.html"

# Build and verify the exact same inputs before allowing an installer to be made.
build_inputs() {
  LC_ALL=C shasum -a 256 VERSION build.sh src/* vendor/* charts/Colour-LICENSE.txt NOTICE.md \
    HeroMatch.lua "HeroMatch Scan.lua"
}
verify_effect() {
  local name="$1" revision="$2" bundle="$3" arch exports
  local plist="$bundle/Contents/Info.plist" bin="$bundle/Contents/MacOS/$name.ofx"
  plutil -lint "$plist"
  test "$(plutil -extract CFBundleIdentifier raw "$plist")" = "com.magicolors.$name.OFX"
  test "$(plutil -extract CFBundleVersion raw "$plist")" = "$revision"
  test "$(plutil -extract CFBundleShortVersionString raw "$plist")" = "$version"
  codesign --verify --all-architectures --strict "$bundle"
  lipo "$bin" -verify_arch arm64 x86_64
  for arch in arm64 x86_64; do
    exports=$(nm -arch "$arch" -gU "$bin")
    grep -q ' _OfxGetNumberOfPlugins$' <<<"$exports"
    grep -q ' _OfxGetPlugin$' <<<"$exports"
    otool -arch "$arch" -l "$bin" | grep -E 'minos 13[.]0([.]0)?$'
  done
  lipo -info "$bin"
}
build_effect() {
  local name="$1" revision="$2"
  shift 2
  local B="$stage/$name.ofx.bundle"
  mkdir -p "$B"/Contents/{MacOS,Resources}
  cp vendor/LICENSE.md "$B/Contents/Resources/OpenFX-License.txt"
  cp charts/Colour-LICENSE.txt "$B/Contents/Resources/Colour-LICENSE.txt"
  cp NOTICE.md "$B/Contents/Resources/"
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
<key>LSMinimumSystemVersion</key><string>13.0</string>
</dict></plist>
PLIST
  clang++ -std=c++17 -arch arm64 -arch x86_64 -mmacosx-version-min=13.0 \
    -Wall -Wextra -Werror -O3 -fvisibility=hidden -fvisibility-inlines-hidden \
    -Ivendor -bundle "$@" -o "$B/Contents/MacOS/$name.ofx"
  codesign --force --sign - --timestamp=none "$B"
  verify_effect "$name" "$revision" "$B"
}

matcher_revision=18
chart_revision=4
if [[ "${1:-}" == --verify ]]; then
  if ! build_inputs | cmp -s - build/native-inputs.sha256; then
    echo "Build missing or inputs changed. Run ./build.sh and ./test.sh before packaging." >&2
    exit 1
  fi
  shasum -a 256 -c build/native-binaries.sha256
  verify_effect HeroMatch "$matcher_revision" dist/HeroMatch.ofx.bundle
  verify_effect HeroMatchCharts "$chart_revision" dist/HeroMatchCharts.ofx.bundle
  exit 0
fi
[[ $# == 0 ]] || { echo "Usage: ./build.sh [--verify]" >&2; exit 2; }
mkdir -p build dist
stage=$(mktemp -d "$PWD/build/native.XXXXXX")
build_inputs > "$stage/inputs.sha256"
build_effect HeroMatch "$matcher_revision" -DHM_MAC_PANEL -fblocks -fobjc-arc src/Plugin.cpp src/Group.mm -framework Cocoa -framework Accelerate
build_effect HeroMatchCharts "$chart_revision" src/ChartPlugin.cpp
build_inputs | cmp - "$stage/inputs.sha256"
# Stage both effects first so a failed compile leaves the previous binaries intact.
for name in HeroMatch HeroMatchCharts; do
  bundle="$name.ofx.bundle"
  if [[ -e "dist/$bundle" ]]; then mv "dist/$bundle" "$stage/prior-$bundle"; fi
  mv "$stage/$bundle" "dist/$bundle"
done
mv "$stage/inputs.sha256" build/native-inputs.sha256
shasum -a 256 dist/HeroMatch{,Charts}.ofx.bundle/Contents/MacOS/*.ofx > build/native-binaries.sha256
