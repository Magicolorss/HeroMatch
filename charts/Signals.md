# HeroMatch synthetic signals

These original charts exercise the shot matcher on controlled inputs. Use the same chart on the hero and its variants. Start with **Full frame** so the gray strip contributes to the measurement. A crop containing only black or below-black values can legitimately produce no reading.

## What each pattern measures

| Pattern | Reading the chart | Source of values |
| --- | --- | --- |
| PLUGE / BT.814 SDR | The upper blocks use 10-bit levels 48, 64, 80 and 940 from left to right. The lower strip shows repeated dark pairs and a gray scale. | [ITU-R BT.814-4, Annex 2, Table 2](https://www.itu.int/dms_pubrec/itu-r/rec/bt/R-REC-BT.814-4-201807-I%21%21PDF-E.pdf#page=7) |
| PLUGE / BT.814 HLG | The upper blocks use 48, 64, 80 and 399. HLG places the positive near-black patch much closer to zero in linear light. | [ITU-R BT.814-4, Annex 2, Table 3](https://www.itu.int/dms_pubrec/itu-r/rec/bt/R-REC-BT.814-4-201807-I%21%21PDF-E.pdf#page=8) |
| Near black / EBU 3373 | The upper seven blocks use 32, 48, 56, 64, 72, 80 and 96. Test whether values around black remain distinct. | [EBU Tech 3373, §1.6, Table 10](https://tech.ebu.ch/docs/tech/tech3373.pdf#page=13) |
| ACES / 17-step wedge | The center gray is 0.18. The upper 17 chips step from −8 to +8 EV. The lower strip spans negative values, zero, three closely spaced chips around 0.0078125, 0.18 and 1.0. | Original layout using the [Academy ACEScct transfer function](https://docs.acescentral.com/encodings/acescct/). |
| AP1 / Hue and highlight | Twelve hues repeat at two-stop increments across seven rows. The maximum channel increases from 0.01125 to 46.08. A neutral 0.18 patch spans the bottom row. | Original synthetic triplets relative to [AP1 primaries](https://docs.acescentral.com/encodings/acescct/). |

## Signal domain

The numeric probes start with nominal narrow-range code 64 for black and 940 for white. Convert the level to a normalized signal using `s = (code − 64) / 876`. For SDR, the test uses `s / 4.5` on the linear toe and 1 at white, following [BT.709-6, §1.2](https://www.itu.int/dms_pubrec/itu-r/rec/bt/R-REC-BT.709-6-201506-I%21%21PDF-E.pdf#page=4). The HLG samples use the low branch of the inverse camera transfer, `s² / 3`, from [BT.2100-3, Table 5](https://www.itu.int/dms_pubrec/itu-r/rec/bt/R-REC-BT.2100-3-202502-I%21%21PDF-E.pdf#page=7). The lab deliberately extends these functions below zero with odd symmetry to test signed values. Each neutral maps to equal scene-linear AP1 channels. A strip of 0.01125, 0.045, 0.18, 0.36 and 0.72 anchors all three near-black tests.

**Use the patterns for matching and signal-path diagnostics only.** The layouts, signed extensions and gray anchors are specific to this lab. These procedures do not establish monitor alignment or signal conformance. An ACES 2.0 Output Transform can remap contrast or hide sub-black detail. The original code values apply at the numerical input probe. They are not predicted display codes, PQ targets or luminance readings.

## Matching checks

The hero is unmodified. Warm shifts the exposure by −0.85 EV and applies Bradford cone factors 1.032, 1 and 0.865. Bright raises the exposure by 1.15 EV without a cast. Cool lowers exposure by 0.33 EV and uses Bradford factors 0.968, 1 and 1.14. The solver works in CAT16, so saturated charts can retain small color differences.

Run `./test.sh` in the source directory. The numerical tests in `tests/signals.cpp` work on floating-point arrays at 320 × 180 and 1280 × 720. They check signed near-black values through ACEScct and the corrected output of the scalar transform, with a tolerance of 0.1 of a 10-bit code step when mapped back through the synthetic input transfer. They also check the ACEScct breakpoint and 18% gray. Estimated exposure must be within 0.002 EV for the neutral patterns and Bright, and 0.01 EV for the two tinted hue patterns. The reported residual ratio divides summed absolute linear AP1 error after correction by that before correction. A ratio of 0.08 means 8% of the original error remains on that particular synthetic pattern.
