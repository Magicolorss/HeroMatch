#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build
for name in native host charts quality render sampling median signals adaptation skin coverage temporal gates pair twelve binary; do
  clang++ -std=c++17 -Wall -Wextra -Werror -Ivendor -Isrc -O1 -g -fsanitize=address,undefined -fno-sanitize-recover=all tests/$name.cpp -framework Accelerate -o build/test-$name
  if [[ "$name" == binary ]]; then
    ./build/test-binary | python3 -B tests/color.py
    echo 'Bradford, synthetic Bradford-generated casts'
    ./build/test-binary dist/HeroMatch.ofx.bundle/Contents/MacOS/HeroMatch.ofx bradford | python3 -B tests/color.py
  else ./build/test-$name; fi
done

if [[ -x build/lua-5.1.5/src/lua ]]; then
  L=build/lua-5.1.5/src/lua
elif command -v lua5.1 >/dev/null; then
  L=lua5.1
elif [[ -x "/Applications/DaVinci Resolve/DaVinci Resolve.app/Contents/Libraries/Fusion/fuscript" ]]; then
  L="/Applications/DaVinci Resolve/DaVinci Resolve.app/Contents/Libraries/Fusion/fuscript"
else
  echo "Use Lua 5.1 or Resolve's fuscript for the group and panel tests." >&2
  exit 1
fi
for name in group queue panel selection scan continuity visibility recovery resolve_flags fixed cleanup; do
    if [[ "$L" == */fuscript ]]; then
        "$L" -l lua tests/$name.lua | grep 'PASS'
    else
        "$L" tests/$name.lua
    fi
done
python3 -B tests/aces2.py
python3 -B tests/preview.py
