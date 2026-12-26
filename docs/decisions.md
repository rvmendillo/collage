# Decisions

## 2026-12-26, first release

Requested: a native iOS collage app in the spirit of InCollage; the spec-driven setup of `basic_bodice`, BMAD first; creative frames at social sizes; white inline borders; collages composed into a larger collage; an automatic mode that keeps subjects and background visible; one color scheme, with an option to use it everywhere; a working picker; any photos can be selected and those that do not match are filtered out, moved to another collage of the larger one, or put in a separate collage.

Answered:
- The color scheme changes photos only. Borders stay as the user set them.
- The automatic mode runs on the device only.
- `main` starts with one starter commit.

Chosen:
- iOS 26, XcodeGen and an unsigned IPA from GitHub Actions, as in `basic_bodice`.
- Skin protection works on skin hues, in photos where people were found, instead of a cut-out mask. It leaves no halo around people. Sand and wood in those photos also change less.
- Sorting thresholds are in one place (`Tuning`). They are first estimates and need tuning on real photo sets.
- When no photos match at the chosen strictness, sorting relaxes to the closest pair, so a selection of two usable photos or more always gives a collage.
