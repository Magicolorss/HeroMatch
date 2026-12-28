#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
version="$(cat VERSION)"
name="HeroMatch-$version-macOS-arm64"
./package.sh
tmp="$(mktemp -d "$PWD/build/release.XXXXXX")"
folder="$tmp/$name"
mkdir -p "$folder"/{vendor,charts,docs}
cp "dist/$name.pkg" README.md CONTRIBUTING.md NOTICE.md "Quick Start.html" "$folder/"
if [[ -f LICENSE ]]; then cp LICENSE "$folder/"; fi
cp vendor/LICENSE.md vendor/REVISION "$folder/vendor/"
cp charts/*.md charts/Colour-LICENSE.txt "$folder/charts/"
cp docs/*.md docs/*.csv "$folder/docs/"
(cd "$folder"; shasum -a 256 "$name.pkg" > SHA256SUMS)
ditto -c -k --norsrc --noextattr --keepParent "$folder" "dist/$name.zip"
(cd dist; unzip -tq "$name.zip"; shasum -a 256 "$name.zip" "$name.pkg" > SHA256SUMS;shasum -a 256 -c SHA256SUMS)
