#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
version="$(cat VERSION)"
name="HeroMatch-$version-macOS-universal"

# Explicit public allowlist. Never include a lab export, camera media or local logs.
files=(
  VERSION README.md CONTRIBUTING.md NOTICE.md "Quick Start.html"
  vendor/LICENSE.md vendor/REVISION
  charts/Signals.md charts/aces2.md charts/Colour-LICENSE.txt
  docs/Testing.md docs/Scene-04.md docs/Scene-04.csv
)
if [[ -f LICENSE ]]; then files+=(LICENSE); fi
for f in "${files[@]}"; do
  [[ -f "$f" && -s "$f" && ! -L "$f" ]] || { echo "Check release input: $f" >&2; exit 1; }
done
./package.sh
tmp="$(mktemp -d "$PWD/build/release.XXXXXX")"
folder="$tmp/$name"
mkdir -p "$folder"/{vendor,charts,docs}
for f in "${files[@]}"; do cp "$f" "$folder/$f"; done
cp "dist/$name.pkg" "$folder/"
(cd "$folder"; shasum -a 256 "$name.pkg" "${files[@]}" > SHA256SUMS)
ditto -c -k --norsrc --noextattr --keepParent "$folder" "$tmp/$name.zip"
unzip -tq "$tmp/$name.zip"
ditto -x -k "$tmp/$name.zip" "$tmp/unpacked"
diff -rq "$folder" "$tmp/unpacked/$name"
(cd "$tmp/unpacked/$name"; shasum -a 256 -c SHA256SUMS)
mv "$tmp/$name.zip" "dist/$name.zip"
(cd dist; shasum -a 256 "$name.zip" "$name.pkg" > SHA256SUMS; shasum -a 256 -c SHA256SUMS)
