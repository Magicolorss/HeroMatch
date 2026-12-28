# HeroMatch

**0.8.0 · Fixed node preview · Apple Silicon**

Match exposure and color balance across a scene in DaVinci Resolve. Pick one shot as the visual reference, choose the other clips, and run the pass from the Color page. Each target gets its own HeroMatch OFX node in a new local grade version. You can trim, freeze or restore each shot independently.

HeroMatch uses a native CPU effect and a Lua panel inside Resolve. The effect expects **ACEScct / AP1** at its input. The panel works with individual clips on the Color page, without a companion app, a compound clip or a Fusion composition.

## Install

1. Build the preview with [these instructions](CONTRIBUTING.md) or use the matching `HeroMatch-0.8.0-macOS-arm64.zip` test kit. The earlier public 0.7.0 download uses single-node matching. The automatic **Source code** download is for building from source.
2. Back up your project. Quit Resolve and check for an existing HeroMatch installation in both user and system locations. Keep only one copy active.
3. On a test Mac, unpack the ZIP and run `HeroMatch-0.8.0-macOS-arm64.pkg` if permitted by your facility. The preview installer is unsigned and unnotarized. The native bundles are ad hoc signed. If installation is blocked, consult your administrator.
4. Relaunch Resolve. Look under **Effects → Magic Color** for **HeroMatch** and **HeroMatch Charts**. Under **Workspace → Scripts**, check for **HeroMatch Live**, **HeroMatch Scan 3** and **HeroMatch Scan**.

The native build targets Apple Silicon and macOS 13 or later. The tested host was Resolve Studio 21.2.2.9. Check [the test report](docs/Testing.md) for the exact configuration and limitations. To rehearse without opening a project, open `Quick Start.html` from the download in a browser.

## Fixed tree · 01 Balance

Set up your template once. On the **Color** page, use a single Clip layer. Put one HeroMatch effect by itself in **01 Balance** on the reference and each target. Keep it enabled, local and non-shared. Use your own Contrast, Look and other nodes as usual. For the first test use a duplicate and keep the same order and node numbers on all shots.

1. Select the hero’s Balance node and press **Add Hero Shot**.
2. Check **Target node → 01 Balance**. The panel detects the hero’s slot and lists other nodes by index and label. Press **Add Shots**.
3. Check **Live**, confirm the count and click **Match**. Keep Resolve in front, the graph in **Clip** mode and the **Effects → Settings** inspector open.

The fixed path uses the existing OFX instance in a new local version. It recalls the hero’s reference and applies **Live Match** on the chosen target node. It keeps each target’s own effect settings. Only the hero’s dedicated node is bypassed after a pass. A missing, mixed, empty, bypassed or ambiguous slot is protected. The panel cannot insert an OFX into an empty numbered node. Resolve may show different numbers with custom numbering, so verify the label and graph index. Do not use shared nodes.

On macOS this mode uses named controls through **System Events**. It requires English Resolve menus and may need Automation and Accessibility permission from your facility. It does not use screen coordinates or the clipboard. If a prompt appears, resolve it before retrying. If permissions are unavailable, you can still use the single-node workflow. Review your grade versions and the actual image. **Restore versions** returns to the originals.

## Single-node workflow

> **Work in a duplicate project.** Single-node mode copies the hero’s entire clip grade. The panel detects several kinds of existing grades, but the scripting API can miss primary adjustments. Start with clean nodes and local grade versions.

Set the project to **ACEScct**, verify the ACES version and assign the appropriate input transform for each camera. Use one node stack layer. On the Color page, switch the graph to **Clip**. Start with one empty, enabled, connected serial node per shot. Leave target nodes unlabeled.

1. **Add Hero Shot** — Pause on a representative frame. Add HeroMatch to the reference node only. For a first pass, keep single-frame sampling. Click **Add Hero Shot** in the OFX settings. The panel opens with an empty shot list. If the shortcut fails, confirm the node says **Live** and open **Workspace → Scripts → HeroMatch Live**.
2. **Add Shots** — Load the hero’s Color group. An ungrouped hero selects ungrouped clips on the same video track. To expand across groups and tracks, check **Whole timeline** and press **Add Shots** again. There is no four-shot cap. Double-click a row to exclude it, or open **Choose by #** and enter a range such as `1, 4-8, 12`. **Select only** replaces the selection. **Include** adds to it.
3. **Match** — Review the count, sample times and protected rows. Confirm that the hero’s OFX Status starts with **Live**, tick **Hero Status shows Live** and press **Match N shots**. Keep the Color page active while the playhead moves. After a successful pass, the panel bypasses the hero node.

## Review, freeze and restore

- **Next unvisited** jumps to a copied shot. Check the image, scopes and node Status. A completed copy confirms the node was created. **Strict review** can still bypass a poor fit.
- **Live** adapts frame by frame. To hold a correction on one shot, pause on a representative frame and use **Check Match → Freeze Live Match**.
- For **3 or 5 frames**, press **Scan Frames**, wait for the playhead to return, then capture the hero or check and freeze the target within 60 seconds of starting the scan. Check the accepted frame count. Use **Require all frames** to reject partial scans.
- **Stop** ends the pass between clips. If you try to close the panel with recovery pending, choose **Keep open** to retain your Restore history. Use **Restore versions** before closing the panel to reselect the original target grades. It keeps the generated versions. Retry blocked rows after resolving locks or changes. After closing the panel, switch back manually using Resolve’s local versions. Re-enable the hero node before another capture.

## When the image looks unchanged

Use **Check Match**. A **Live bypass** message means the node has left that frame unchanged. In our [same-scene camera test](docs/Scene-04.md), Strict review bypassed every different camera angle. A controlled comparison with Strict review off produced 12 corrections. Inspect the result, especially faces against different backgrounds, before accepting any correction.

## What the match measures

HeroMatch compares sampled tonal distributions in linear light using CAT16 by default, with Bradford available for new captures. It estimates global exposure and color balance. A tight close-up, a bright window or a lighting change can shift the distribution even when the camera settings agree. Review cuts in motion and preserve intentional changes in light.

**Skin protection** reduces color shifts in warm regions while retaining exposure correction. It can also affect warm props and backgrounds. Compare the result on scopes before applying it across a scene.

## Development

See [Contributing](CONTRIBUTING.md) for build instructions and [Testing](docs/Testing.md) to repeat the 12-target workflow, check a second facility or roll back a test installation.

## Public preview

See [preview permissions and third-party notices](NOTICE.md) for testing and contribution terms.
