# HeroMatch 0.8.0 · Facility checks

## Mac compatibility

The universal installer targets macOS 13 or later. Both bundles contain arm64 and x86_64 code and use ad hoc signatures. The PKG is unsigned and unnotarized. Have the facility verify the [release checksums](https://github.com/Magicolorss/HeroMatch/releases/tag/v0.8.0), installation policy and permissions before testing on a spare system.

The Intel checks used simulated OFX hosts under Rosetta. A physical Intel Mac running Resolve remains unverified. Test each combination of Mac, macOS and Resolve you intend to deploy. Keep a backup of the previous plug-ins and scripts.

## 0.8.0 host results

The release payload ran in English DaVinci Resolve Studio 21.2.2.9 on an Apple Silicon MacBook Pro with macOS 26.6.2. The lab used the two OFX bundles and three menu scripts extracted from the universal installer, in a per-user test location. We checked the package manifest, install paths and component choices separately. A system-wide installation on a clean facility Mac remains untested.

| Color page test | Observed result |
| --- | --- |
| Project | ACES 2.0, ACEScct, Rec.709 BT.1886 output, 24 fps |
| Fixed tree | One hero and twelve distinct Sony F65 shots from one scene, each with an 11-node Clip tree and HeroMatch alone on 01 Bal |
| Missing reference at a cut | An ordinary scan supplied 3 of 5 frames. With Require all frames on, the capture was rejected. Capture hero moved two frames into the shot, captured 5 of 5 and kept the twelve selected targets. |
| Whole timeline | All twelve targets had independent local versions. Check Match reported twelve Live corrections at the visited frames with Strict review off, from −0.56 to +1.05 EV. |
| Clear and recovery | Cancel left the versions unchanged. Reset matches preserved all thirteen HeroMatch instances. A new five-frame hero and second match on all twelve targets succeeded without reinserting the effect. Remove HeroMatch left thirteen clean versions without the effect. Restore reselected the exact matched versions. |
| Surrounding grades | Labels, tool lists and enabled states matched for 130 neighboring nodes. All 117 available CDL records matched the baseline. |

These are sampled checks. Live evaluates each rendered frame. A five-frame hero does not lock a five-frame target correction. Resolve does not expose every grade parameter through scripting. Compare motion, skin, highlights, scopes and lighting intent before approving a shot.

The local suite produced 75 passing checks. Both architectures also loaded both packaged OFX bundles in simulated hosts. Tests covered 24 and 25 fps, CAT16 and Bradford, one, three and five samples, 144 locks and 144 simulated restores per architecture.

## Check your own fixed tree

1. Duplicate the project. Confirm **ACES 2.0**, the camera input transforms and **ACEScct / AP1** at the chosen node. Use the English Color page in **Clip** mode, with one stack layer and local grades. Record each active version, grade, node label, effect and enabled state.
2. Prepare one hero and twelve shots from the same scene. Put HeroMatch alone on **01 Bal** on every clip. Keep other grades on separate nodes. Use local, enabled, non-shared nodes and unlocked tracks.
3. Open **Effects → Settings** on the hero. Click **Add Hero Shot**, select **01 Bal** and use **Whole timeline → Add Shots**. Try an incorrect node number first. Confirm the affected shots are protected. Reselect **01 Bal** and press **Add Shots**. Previously protected targets may now be excluded. Check the names and use **Include all** only if you intend to match all twelve.
4. Check **Live** and match. Check each target’s active version, **Check Match** status and neighboring nodes against the baseline. Inspect the image in motion. Bypass can leave a target unchanged even when the pass finishes.
5. Open **Clear** and cancel once. Confirm no change. Try **Reset matches**. Confirm the instances remain and repeat the pass. Then review the scope, confirm **Remove HeroMatch** and inspect each clean version. Check that the original versions, adjacent grades and unrelated effects remain. With the same panel open, choose **Restore versions** and verify the previous versions are active.
6. Separately, try a pinned reference at the first frame of a shot with **5 frames** and **Require all frames**. If the reference is missing, click **Capture hero**. Check the sample frame, full count and selection before another match. Verify a shot too short for a full scan cannot silently supply an incomplete reference.

## Earlier fixed-tree preview

Use **Target node → 01 Bal** with an enabled, local, non-shared HeroMatch instance already placed on that node of each shot. Put HDR work, other effects and window corrections on separate nodes. Fixed mode never uses the whole-grade copy command. It creates a new local version and invokes the chosen node's own Live Match action. The hero node is bypassed after matching. Re-enable it before another capture.

- In a three-node Resolve Studio 21.2.2.9 test, the panel detected the first node, protected all targets for an incorrect slot and skipped an empty slot. Eleven prepared shots matched through a test launch. All eleven had a Live readout. The primary records, neighboring labels, tools and enabled states matched the baseline. Restore returned all eleven to their prior grades.
- The installed panel then ran on a separate eleven-node template in Resolve Studio 21.2.2.9. The hero and twelve distinct camera shots had an enabled HeroMatch on **01 Bal**. Group selection returned four targets, Whole timeline returned twelve, and **Check Match** returned twelve Live EV readings with Strict review off. The other 130 nodes retained their labels, tool lists and enabled states. All 117 available primary records matched the baseline. Restore reselected the twelve originals, and after re-enabling the hero all 143 node records matched. This verifies the metadata and the Live readouts, not every possible grading parameter.
- These earlier checks paired a development panel with the 0.7.0 matcher. They predate the 0.8.0 cleanup workflow. The kit excludes private grade templates and camera data.
- These checks compare the grade metadata Resolve exposes. Inspect keys, motion, OFX parameters and the image independently in a duplicate project before using a template on client material.

### If matching stops

Keep the Color page in **Clip** mode, open **Effects → Settings**, leave Resolve in front and close Project Manager. Resolve menus must be in English. Fixed matching and Clear use macOS System Events to operate named Resolve controls. Under **System Settings → Privacy & Security**, check **Automation → DaVinci Resolve → System Events** and **Accessibility → DaVinci Resolve**. Proceed only if your facility authorizes these controls. Ordinary single-node matching can run without System Events. Check Restore if the pass stopped after some versions were created.

## Previous 0.7.0 verification

### Same-scene camera test

See the [12-angle report](Scene-04.md) and [numerical readbacks](Scene-04.csv). With Strict review enabled all twelve different camera shots bypassed correction. In a second set of local versions, Strict review off produced twelve locked corrections. Always inspect the OFX status. A completed node copy alone cannot confirm a match.

### Earlier controlled baseline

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

## Repeat the single-node workflow at your facility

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
