# HeroMatch 0.8.0

Match exposure and white balance to a hero shot on the **Color** page of DaVinci Resolve Studio. Choose a node in your existing tree and review each target in its own local grade version. The native OFX and Lua panel run inside Resolve.

[Download the Mac kit](https://github.com/Magicolorss/HeroMatch/releases/download/v0.8.0/HeroMatch-0.8.0-macOS-universal.zip) · [Release and checksums](https://github.com/Magicolorss/HeroMatch/releases/tag/v0.8.0) · [Facility test and rollback](docs/Testing.md)

## Install on a test Mac

- **macOS 13 or later** and a compatible version of Resolve Studio in English. Apple Silicon is the tested host. Both OFX bundles include Intel code. The Intel tests used a simulated host under Rosetta. Resolve on physical Intel hardware is unverified.
- **Public preview.** The installer is unsigned and unnotarized. The bundles are ad hoc signed. Have your administrator review the kit and permissions before installation. If macOS blocks it, stop and consult your administrator.

1. Back up your project, quit Resolve and check for old user or system copies. Keep only one set of HeroMatch files active.
2. Unzip the kit and run `HeroMatch-0.8.0-macOS-universal.pkg`. Open `Quick Start.html` for an offline walkthrough.
3. Restart Resolve. Check **Effects → Magic Color** for **HeroMatch** and **HeroMatch Charts**. Under **Workspace → Scripts**, look for **HeroMatch Live**, **HeroMatch Scan 3** and **HeroMatch Scan**.
4. Fixed matching and effect removal use macOS System Events. With facility approval, check **System Settings → Privacy & Security → Automation → DaVinci Resolve → System Events** and **Accessibility → DaVinci Resolve** on each Mac.

## Fixed tree in three steps

**Start in a duplicate project.** Check ACES 2.0 in Project Settings, use the appropriate input transform for each camera and feed HeroMatch **ACEScct / AP1**. On the Color page, use the **Clip** graph, one node stack layer and local grades.

Prepare your template once. Put **HeroMatch alone on 01 Bal** on the hero and every target. Use an enabled, connected, non-shared node. Keep HeroMatch off the Group and Timeline graphs. Keep HDR, primaries, windows and other effects on separate nodes. The number selects an existing instance. HeroMatch cannot fill an empty slot. Verify the graph index if you use custom node numbering.

1. **Add Hero Shot** — Select **01 Bal** on the reference clip. Pause away from a cut and open **Effects → Settings**. Start with single-frame sampling. Click **Add Hero Shot**.
2. **Add Shots** — Check **Target node → 01 Bal**. Click **Add Shots** for the hero’s Color group. To include other groups and tracks, tick **Whole timeline** and click **Add Shots** again. Double-click a row to exclude it.
3. **Match** — Check the count and confirm the hero’s OFX status starts with **Live**. Tick **Hero Status shows Live** and press **Match N shots**. Keep the playhead still and leave Resolve in front with **Effects → Settings** open until it finishes.

The panel uses each target’s existing HeroMatch settings on a new local version. Missing, mixed, ambiguous and bypassed slots stay protected. After matching, HeroMatch bypasses the hero node. **Next unvisited** takes you to a target. Use **Check Match** and inspect the image and scopes. **Live bypass** means that frame received no correction.

## Recover or start over

| Goal | In Resolve |
| --- | --- |
| Recover a missing fixed-node reference | Pin the hero in **HeroMatch Live** and click **Capture hero**. At a cut, it moves the scan inside the clip. Check the timecode and frame count. |
| Undo a pass | Choose **Restore versions** while the panel is open. This reselects the prior local versions. Resolve keeps the generated versions. Re-enable the hero node before recapturing. |
| Start over on the same tree | Choose **Clear → Reset matches**. HeroMatch stays on the hero and included clips in fresh versions. Click **Add Hero Shot** again. For a one-node tree choose **01** instead of Single node to reuse these effects. |
| Remove the effect | Choose **Clear**, check the scope and confirm **Remove HeroMatch**. Clean local versions leave the hero and included compatible shots without HeroMatch. Use **Restore versions** to undo the cleanup while the panel is open. To start a new fixed pass from the clean versions, place HeroMatch back on the chosen nodes. |

**Stop** ends the pass between clips. Check the counts after an interruption. Keep the panel open to retry Restore. After closing, you can still select the prior local versions manually in Resolve.

## Other workflows

- **Single node** copies the hero’s entire clip grade into new local target versions. Use only blank, unlabeled targets with one enabled, connected serial node. Resolve can hide some existing adjustments from scripts. Apply HeroMatch to the hero only, select **Single node**, then follow the same Add Shots and Match steps.
- **Shot selection** defaults to the hero’s Color group, or ungrouped clips on the same track if the hero has no group. For a subset, open **Choose by #** and enter `1, 4-8, 12`. **Select only** replaces the selection. **Include** adds to it.
- **Live** adapts frame by frame. To hold a correction, pause on the target and use **Check Match → Freeze Live Match**. For 3 or 5 frames, use **Scan Frames**, wait for the playhead to return and capture or freeze within 60 seconds of starting the scan. **Require all frames** rejects partial scans.

## What the match measures

HeroMatch estimates global exposure and color balance from sampled tones in linear light. It uses CAT16 by default and offers Bradford for new captures. A close-up, bright window or change in lighting can affect the result. In a [same-scene camera test](docs/Scene-04.md), Strict review bypassed all twelve different camera angles. Review each cut in motion. **Skin protection** limits color shifts in warm regions and may affect props and backgrounds.

See [Contributing](CONTRIBUTING.md) to build from source or submit a fix. [Preview permissions and notices](NOTICE.md) cover facility testing and contributions.
