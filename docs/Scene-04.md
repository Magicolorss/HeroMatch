# Same-scene camera test

**HeroMatch 0.7.0** · Resolve Studio 21.2.2.9 · Apple Silicon · 24 fps

The test used the desk two-shot **04_4a** as the hero and twelve other Sony F65 plates from the office set of *Tears of Steel*. All thirteen are different source IDs. They include close-ups, a stage wide with fixtures, reactions, green-screen areas and practical lamps. Some takes have similar framing. The exposure and white balance of each source were left as photographed.

Source credits go to [(CC) Blender Foundation](https://mango.blender.org/production/4-tb-original-4k-footage-available-as-cc-by/) under [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/). The [Xiph archive](https://media.xiph.org/tearsofsteel/tearsofsteel-footage-exr/) supplies the original EXR sequences. No footage is included in the repository.

## Method

Seven consecutive HD frames per plate were decoded, downsampled to 640 × 338 and adapted from linear Rec.709 D65 to ACES AP1 D60 with Bradford adaptation. The test source repeated the seven predecoded frames. Each grade was applied in an independent Color page Clip node. Project Settings showed ACES 2.0, ACEScct, No Input Transform and Rec.709 BT.1886. The input setting is specific to this lab. The match used CAT16, full-frame metering, exposure and balance and five-frame sampling. Each target was checked at the same point of its own seven-frame loop. The test measures the response to framing and lighting across a cut. Long-take motion, export, and calibrated image quality need separate evaluation.

The panel started with four targets in the hero group. Whole timeline expanded the list to twelve. Repeating Add Shots kept the same count. Select only and Include returned the intended selection. The host reported a separate local version on each target. We visited the last target first and then the remaining eleven.

## Results

**Strict review bypassed 12 of 12 targets.** On both the single frame and the scan, the effect reported that the tones differed. The panel successfully copied 12 nodes. Each copied node still evaluates the shot and can leave the frame unchanged. Use **Check Match** to verify.

**With Strict review off, 12 of 12 scans and locks succeeded.** The comparison used fresh local versions and the same 12 inputs. The table shows the OFX’s rounded exposure estimate in EV and the spread between its largest and smallest channel gains in stops. Spread describes the correction, not residual color error. The hero used center frame 100. Source frame numbers come from the EXR filenames.

| # | Plate | Framing | Center | Live EV | Locked EV | Spread |
| ---: | --- | --- | ---: | ---: | ---: | ---: |
| 1 | 04_2a | Doorway side | 90 | +0.69 | +0.69 | 0.35 |
| 2 | 04_2b | Stage wide | 90 | +0.55 | +0.56 | 0.72 |
| 3 | 04_2d | Three at the door | 200 | -0.06 | -0.06 | 0.21 |
| 4 | 04_2e | Doorway reaction | 90 | +0.12 | +0.12 | 0.31 |
| 5 | 04_4b | Eyepiece close | 168 | +1.18 | +1.19 | 0.09 |
| 6 | 04_4c | Window portrait | 180 | -0.11 | -0.11 | 0.25 |
| 7 | 04_4e | Turn to desk | 296 | +0.56 | +0.53 | 0.20 |
| 8 | 04_4g | Low angle | 225 | +0.47 | +0.48 | 0.12 |
| 9 | 04_4h | Reverse angle | 130 | -0.07 | -0.07 | 0.53 |
| 10 | 04_4i | Desk profile | 90 | +0.72 | +0.72 | 0.23 |
| 11 | 04_4j | Close-up | 125 | +0.73 | +0.74 | 0.19 |
| 12 | 04_4k | Lamp wide | 371 | +0.15 | +0.15 | 0.20 |

Both passes restored all 12 original target versions. In an additional check, the native arm64 plug-in ran directly on the same numerical inputs in an isolated host. The largest difference between its five-frame exposure estimate and the rounded Resolve readback was 0.020 EV. The two paths use the same solver, so agreement helps check integration and does not establish perceptual accuracy.

## What to review in a grade

- Review #2 and #9 first. The wide stage and reverse angle contain substantially different backgrounds, including green screen. Their channel spreads were 0.72 and 0.53 stops. Check the wall, neutral props and skin before accepting a global white-balance change.
- Review #5 at +1.19 EV. A close-up changes how much of the frame is occupied by the subject. A darker face can be intentional.
- Start with Strict review enabled. When it bypasses, choose a more similar reference or a comparable sample area. If comparing with Strict review off, change it on the hero before copying and review the new versions individually. The test did not change the public default.

These measurements are from short camera excerpts. They do not demonstrate automatic creative approval or a ground-truth exposure for any angle.
