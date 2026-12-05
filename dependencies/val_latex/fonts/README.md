# Bundled fonts

| Font | Files | Licence |
|---|---|---|
| Latin Modern Math 1.959 (GUST e-foundry) | `latin-modern-math/latinmodern-math.otf` | GUST Font License (`latin-modern-math/GUST-FONT-LICENSE.txt`), redistributed unmodified |
| STIX Two Math 2.13 (The STIX Fonts Project, from TeX Live's stix2-otf) | `stix-two-math/STIXTwoMath-Regular.otf` | SIL Open Font License 1.1 (`stix-two-math/OFL.txt`), redistributed unmodified; the fallback for symbols Latin Modern Math lacks |

The fonts are embedded into Dart by `just embed-fonts`
(`lib/src/font/data/latin_modern_math_data.dart`,
`lib/src/font/data/stix_two_math_data.dart`); regenerate after replacing
a file.

The test fonts under `test/fonts/` (all SIL Open Font License) are
fixtures only and are not shipped; `test/fonts/README.md` lists them.
