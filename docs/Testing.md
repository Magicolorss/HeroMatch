# HeroMatch 0.8.0 · Target node preview

## Fixed tree checks

Use **Target node → 01 Bal** with an enabled, local, non-shared HeroMatch instance already placed on that node of each shot. Put HDR work, other effects and window corrections on separate nodes. Fixed mode never uses the whole-grade copy command. It creates a new local version and invokes the chosen node's own Live Match action. The hero node is bypassed after matching. Re-enable it before another capture.

- In a three-node Resolve Studio 21.2.2.9 test, the panel detected the first node, protected all targets for an incorrect slot and skipped an empty slot. Eleven prepared shots matched through a test launch. All eleven had a Live readout. The primary records, neighboring labels, tools and enabled states matched the baseline. Restore returned all eleven to their prior grades.
- The installed panel then ran on a separate eleven-node template in Resolve Studio 21.2.2.9. The hero and twelve distinct camera shots had an enabled HeroMatch on **01 Bal**. Group selection returned four targets, Whole timeline returned twelve, and **Check Match** returned twelve Live EV readings with Strict review off. The other 130 nodes retained their labels, tool lists and enabled states. All 117 available primary records matched the baseline. Restore reselected the twelve originals, and after re-enabling the hero all 143 node records matched. This verifies the metadata and the Live readouts, not every possible grading parameter.
- The host test used the 0.8.0 panel with the installed 0.7.0 matcher. This preview kit keeps the same matcher code, updates the bundle version and clarifies two panel messages. It is unsigned and unnotarized. The full installer has not been run over the test account. The private grade templates and camera data are excluded.
- These checks compare the grade metadata Resolve exposes. Inspect keys, motion, OFX parameters and the image independently in a duplicate project before using a template on client material.

### If matching stops

Keep the Color page in **Clip** mode, open **Effects → Settings**, leave Resolve in front and close Project Manager. Resolve menus must be in English. The fixed-slot action uses macOS System Events to select the effect, recall the pinned reference and apply Live Match. Under **System Settings → Privacy & Security**, check **Automation → DaVinci Resolve → System Events** and **Accessibility → DaVinci Resolve**. Proceed only if your facility authorizes these controls. Ordinary single-node matching does not use System Events. Check Restore if the pass stopped after some versions were created.

## Previous 0.7.0 verification

## Same-scene camera test

See the [12-angle report](Scene-04.md) and [numerical readbacks](Scene-04.csv). With Strict review enabled all twelve different camera shots bypassed correction. In a second set of local versions, Strict review off produced twelve locked corrections. Always inspect the OFX status. A completed node copy alone cannot confirm a match.

## Earlier controlled baseline

The matching workflow used for the public preview was exercised in **DaVinci Resolve Studio 21.2.2.9** on Apple Silicon. Resolve’s Color Management panel showed **ACES 2.0**, **ACEScct** and **Rec.709 BT.1886**. The test used predecoded Sony F65 camera data and a controlled input generator. **No Input Transform** was specific to that setup. Use the correct camera input transform for your own material.

Each timeline used one hero and **three repetitions of four variations of the same take**. This exercised the queue, version management and response to known changes. The separate test above covers different angles in one setting. The host used a per-user installation. A facility should verify the system installer on a test machine before deployment.

| Check | 24 fps | 25 fps |
| --- | ---: | ---: |
| Frames accepted on hero scan | 5/5 | 3/3 |
| Initial group → whole timeline | 4 → 12 | 4 → 12 |
| Independent target versions created | 12/12 | 12/12 |
| Successful review jumps | 12/12 | 12/12 |
| Full scan and freeze | 12/12 | 12/12 |
| Original target versions restored | 12/12 | 12/12 |
| Locked readings reproduced after reopening | 12/12 | 12/12 |

The OFX reported these corrections at the tested frame in each clip. The pulse introduced a single-frame exposure change. These rounded readings describe the estimated correction. Independent measurements of the output image would be needed to establish residual color error.

| Variation | Single-frame Live | Multi-frame lock |
| --- | ---: | ---: |
| Warm | +0.85 EV | +0.85 EV |
| Bright | −1.15 EV | −1.15 EV |
| Cool | +0.33 EV | +0.33 EV |
| Pulse | +0.71 EV | +0.84 EV |

## Repeat the workflow at your facility

You can reproduce the UI checks with your own footage. The numerical values above depend on specific inputs and are not targets for a different scene.

1. **Prepare a duplicate.** Back up the project, then use a duplicate to create one timeline per frame rate. Confirm ACES 2.0 in Color Management and verify the camera input and output transforms. Use one enabled, unlocked video track. Place one hero first, then twelve separate target clips. Use one node stack layer, local grades and a single clean, enabled, connected Clip node on each shot.
2. **Group the clips.** Assign the hero and four targets to Color group A, the next four to B and the last four to C. Keep group-level corrections neutral for the first test. Record the initial grade version on every clip.
3. **Capture.** Put HeroMatch on the hero node only. Pause well inside a shot. Choose five frames at 24 fps or three at 25 fps to repeat the test. Click **Scan Frames** and wait for the playhead to return. Press **Add Hero Shot** within 60 seconds. Confirm the correct hero, all requested frames and an empty queue.
4. **Check the queue.** Press **Add Shots**. Expect four selected. Check **Whole timeline**, press **Add Shots** twice and expect twelve unique targets. Under **Choose by #**, enter `1-4` and press **Select only**, then enter `4-12` and press **Include**. Verify twelve selected, with original grades still active.
5. **Match and review.** Check the hero Status, confirm **Live** and press **Match 12 shots**. Verify the hero bypass and one active local HeroMatch version on each target. Visit the last target first, then use **Next unvisited**. Count only jumps to the correct clip and sample frame.
6. **Test independence.** Scan and freeze a target. Confirm another target remains Live. Repeat for the other clips. Record the accepted frame count, estimated exposure and color spread. Compare the image on scopes and during playback.
7. **Recover and reopen.** Press **Restore versions** before closing the panel. Confirm **12 restored / 0 to review** and verify each original grade. Save and reopen the duplicate, recall the saved matches and compare their locked readings. Return to the originals.

## Evaluate a real scene

Use a hero plus twelve **distinct** shots from one scene. Include wide and close shots, reverse angles, changes in light direction and different ratios of subject to background. Record which differences in light should remain. Make a manual reference pass separately, then compare the same frames with and without HeroMatch using the same output transform.

For each cut, note the subject, intended look, sampled frame, Live or Locked state, accepted frame count and visible artifacts. Inspect skin, neutrals and clipped highlights, and play through the cut to check for exposure drift. Record bypassed fits and manual corrections alongside successful matches. Keep the originals available throughout.

## Troubleshooting and rollback

- **No panel** — Check **Workspace → Scripts → HeroMatch Live**. Automatic dispatch uses English menu names. Confirm that both effects and the three scripts came from the same release.
- **Protected or excluded shot** — Check the Details column, node count, track locks, local version names and group membership. A transparent graphic on an enabled upper track can still count as coverage.
- **Missing scan frames** — Move away from the cut, pause, scan again and check the return timecode. Do not freeze a partial scan if you require the full window.
- **Interrupted restore** — Keep the panel open and return to the original project and timeline. Check changed versions and tracks, then retry **Restore versions**. If the panel has closed, reselect each original local version in Resolve.

For a system installation, quit Resolve and back up the project before changing files. Move the two HeroMatch bundles and all three menu scripts outside their discovery folders. Restore any prior compatible set together and reopen your backed-up project.

| System folder | HeroMatch files |
| --- | --- |
| `/Library/OFX/Plugins` | `HeroMatch.ofx.bundle`, `HeroMatchCharts.ofx.bundle` |
| `/Library/Application Support/Blackmagic Design/DaVinci Resolve/Fusion/Scripts/Utility` | `HeroMatch Live.lua`, `HeroMatch Scan 3.lua`, `HeroMatch Scan.lua` |

For a per-user or managed deployment, use that installation’s original paths and rollback procedure. Keep unrelated effects and scripts in place.
