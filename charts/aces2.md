# ACES 2.0 chart and output-transform checks

## What this measures

RC 5 repeats the numerical runs with CAT16 and Bradford selected separately. The lab warm and cool presets were generated with a Bradford adaptation, so verify both synthetic model directions with tests/adaptation.cpp before evaluating any advantage. The original baseline notes below refer to CAT16. See the current verification report for side-by-side figures.

HeroMatch works on ACEScct scene values. Display rendering is a separate step. The test loads the arm64 OpenFX binary, supplies numbers through a mock OpenFX host and compares the input, Live and frozen samples. Neither the plug-in nor the installer loads OpenColorIO. The source kit contains only the numerical reference and test programs. No image files, media I/O, screens or display measurements are involved.

The new eight-column, four-row test patch layout is defined in `tests/aces2.py`. The first 21 cells form a linear AP1 neutral wedge from black to 128, including the ACEScct transition at 0.0078125, 18% grey, diffuse white and over-range values. The remaining 11 cells include primary and secondary colors, colored highlights, a negative red value and a warm midtone. Each target is two stops above or below the hero. The chart is synthetic and contains no measured material samples.

## Standard offline regression

From the source root after `./build.sh`, run the following with Apple’s command line tools installed.

```sh
python3 -B tests/aces2.py
```

The driver compiles `tests/aces2.cpp` in a temporary folder, loads the plug-in and submits the independent ACEScct vectors from `charts/aces2.json`. It checks all 32 recovered triplets in Live and Freeze to within 0.000002 ACEScct per channel. It also checks the stored neutral anchors against Academy luminance values and estimates residual neutral differences using interpolation immediately around each reference knot. This interpolation applies only to the neutral axis. A full chromatic display transformation requires the direct check below. The offline test does not require network access, Python packages, a Resolve installation or an OCIO installation.

The Academy’s [tone mapping table](https://docs.acescentral.com/system-components/output-transforms/technical-details/tone-mapping/#values) supplies the 0, 0.18, 1 and 2 anchor checks at 100 and 1,000 nits. The test converts the encoded neutral outputs back to nits using the target display transfer function. The anchor tolerance of 0.025 nit covers floating-point and tabulation precision. Source attribution for these values goes to the Academy of Motion Picture Arts and Sciences, ACES Documentation, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).

## Full reference integration

Run the normal build and test suite first so `build/test-binary` is available. For a release check, supply `--binary` followed by the path to the extracted arm64 executable. The default is the bundle in `dist`. The following optional reference command targets Apple Silicon and Python 3.9. It installs the pinned numerical reference in a temporary directory.

```sh
refdir="$(mktemp -d)"
printf '%s\n' 'opencolorio==2.5.2 --hash=sha256:37ec9535a4e8d800e1147323be756c0cc6e31f66fc7634ae4cbba74c0c82e246' > "$refdir/requirements.txt"
/usr/bin/python3 -m pip install --disable-pip-version-check --no-deps --only-binary=:all: --require-hashes --target "$refdir" -r "$refdir/requirements.txt"
PYTHONPATH="$refdir" /usr/bin/python3 -B tests/aces2.py --ocio
PYTHONPATH="$refdir" /usr/bin/python3 -B tests/aces2.py --generate "$refdir/regenerated.json"
cmp "$refdir/regenerated.json" charts/aces2.json
```

This check verifies the configuration and regenerates the stored reference on the pinned host. It then applies each complete ACES 2.0 display processor to the *actual* before, Live and locked outputs. It covers both exposure offsets on the 32-patch chart, plus the warm, bright and cool variants of the Classic 24 and Digital SG 140 layouts. That is 556 target patch comparisons per display. The two existing ColorChecker layouts use data attributed in `charts/Colour-LICENSE.txt`.

| Display | View | Intended peak |
| --- | --- | ---: |
| Rec.1886 Rec.709 | ACES 2.0 SDR Rec.709 | 100 nits |
| P3-D65 | ACES 2.0 SDR P3-D65 | 100 nits |
| Rec.2100 PQ | ACES 2.0 HDR with P3-D65 limiting primaries | 1,000 nits |

The error unit is absolute encoded signal difference multiplied by 1023. Input floating-point values remain signed and unquantized. A step here means 1/1023 of normalized signal. This is a numerical comparison with a common hero, independent of display calibration, legal-range scaling or perceptual color-difference measures. Read the reported peak alongside the mean. Neither proves real-camera quality or Resolve’s own display processing.

For the ±2 EV chart, the mean threshold is 0.05 steps and each channel must be within one step except for SDR pairs where both values are within one step of zero. Near zero, the SDR transfer curve can exaggerate tiny signed differences. In the initial run the largest residual was 1.52641 steps on the magenta cell’s green channel in Rec.709. The unclamped reference was −0.0005481 and the result was +0.0009440. The existing 24- and 140-patch comparisons require a mean below 2.5 steps, a peak below 24 and a reduction of at least 90% in mean error. Every case requires a Live-to-Freeze peak below 0.1 steps. These are local regression criteria.

## Reference provenance

- [OpenColorIO 2.5.2](https://pypi.org/project/opencolorio/2.5.2/) Apple Silicon CPython 3.9 wheel SHA-256 `37ec9535a4e8d800e1147323be756c0cc6e31f66fc7634ae4cbba74c0c82e246`. The [OpenColorIO 2.5 release notes](https://opencolorio.readthedocs.io/en/v2.5.2/releases/ocio_2_5.html) describe the built-in ACES 2.0 configurations.
- [OpenColorIO Config ACES v4.0.0](https://github.com/AcademySoftwareFoundation/OpenColorIO-Config-ACES/releases/tag/v4.0.0) Studio configuration `studio-config-v4.0.0_aces-v2.0_ocio-v2.5`, CPU processors with optimization disabled. Serialized configuration SHA-256 `3a48b0421e51d4284ec07187f86b74387321550b65f5a2f237885bf269dbc99e`.
- Independently generated `charts/aces2.json` SHA-256 `673c0e40a76011af808eddad6494526c448c89022521a8a68b95fcd3b72996e6`. The file contains ACEScct and display triplets ordered by view, exposure and row-major patch index. Generation starts from linear ACEScg and has no dependency on HeroMatch's transfer functions or output.
- Copyright Contributors to the OpenColorIO Project. Both [OpenColorIO](https://github.com/AcademySoftwareFoundation/OpenColorIO/blob/v2.5.2/LICENSE) and its [ACES configuration](https://github.com/AcademySoftwareFoundation/OpenColorIO-Config-ACES/blob/v4.0.0/LICENSE) use the BSD 3-Clause license. Neither dependency is redistributed.

