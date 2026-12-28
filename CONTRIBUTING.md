# Contributing to HeroMatch

Good first contributions include small project reproductions described in words, host compatibility fixes, numerical regression cases and clearer panel feedback. Before opening a large change, describe the problem and how you plan to measure the result in an issue.

## Build from a fork

Our build host is an Apple Silicon Mac with Xcode Command Line Tools supporting arm64 and x86_64, Python 3 and Lua 5.1. Both OFX bundles target macOS 13 or later. The test runner searches for `build/lua-5.1.5/src/lua`, then `lua5.1` on your path, then Resolve’s bundled `fuscript`. The standard numerical tests use the Python standard library.

Fork the repository, clone your fork and create a branch for the change. Run these commands from the repository root.

```sh
./build.sh
./test.sh
./package.sh
```

The first command builds two universal OFX bundles under `dist/`. The test suite exercises the host architecture, simulated Resolve controls and offline guide. Packaging checks for stale inputs, reads the installer back and verifies both architectures and all three menu scripts. Record physical Intel Resolve and translated x86_64 tests separately. None of these commands installs the effects in Resolve. Quit Resolve before replacing loaded files.

## Find the relevant code

| Area | Starting points |
| --- | --- |
| OFX controls, capture and persisted grades | `src/Plugin.cpp`, `src/Native.hpp` |
| Transform math and rendering | `src/Match.hpp`, `src/Adaptation.hpp`, `src/Render.hpp` |
| Skin protection and temporal sampling | `src/Skin.hpp`, `src/Temporal.hpp` |
| Color page queue and recovery | `HeroMatch.lua`, `HeroMatch Scan.lua`, `src/Group.mm` |
| Synthetic signals | `src/ChartPlugin.cpp`, `src/Signals.hpp` |

Keep existing OFX identifiers and parameter keys stable so older grades can load. Treat serialized reference and lock formats as compatibility contracts. Preserve the local-version checks around grade writes, removal and restoration. Fixed mode must never copy an entire grade. Test missing and mixed slots, a cut at the hero frame, excluded clips, cleanup cancellation and Restore after cleanup. The panel and native menu dispatch must agree on script names. The three-frame menu script is generated from the scan source during packaging.

## Submit a pull request

1. Reproduce the problem on a clean branch. Add a focused test that fails with the old behavior if practical.
2. Make the smallest change that fixes the problem. If controls change, update the offline guide as well.
3. Run the test suite. For host-facing changes, use the [Resolve checklist](docs/Testing.md) in a duplicate project. State which checks ran in Resolve and which used a simulated host.
4. Include expected and actual behavior, platform, Resolve version, color management, frame rate, and any remaining limitations. For a color change, include a numerical baseline and describe any visible trade-offs.

Keep client images, project archives, private logs, user paths, credentials and build outputs out of submissions. Use synthetic examples or media you are authorized to share. Retain third-party notices.

## Release naming

Use `MAJOR.MINOR.PATCH` for public versions and prefix Git tags with `v`. For example, tag `v0.8.0` corresponds to `HeroMatch-0.8.0-macOS-universal.zip` and `HeroMatch-0.8.0-macOS-universal.pkg`. Use the next patch number for a published fix. Keep prior release assets intact.

Run `./release.sh` after a successful build and tests to create the facility ZIP, PKG and SHA-256 checksums in `dist/`.
