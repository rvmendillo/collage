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

## 2026-12-26, more frames and the whole gallery

Requested: more creative frames; import the whole gallery and auto-collage it.

Chosen:
- The gallery is split by time (gaps of 8 hours) before sorting, so that a library of thousands of photos can be sorted and each collage tells of one occasion.
- Saved gallery collages link to the library and copy their photos when first opened. Copying all of them at once could take gigabytes.
- Read access to the library is asked for in this mode only.

## 2026-12-26, branding

Requested: add branding. Answered: refine the current slanted panes and teal; no watermark on exports. The name question was left open, so the name stays Collage.

Chosen:
- The mark follows the default style of the app: white lines between the panes, none at the edge.
- Each way to start on the home screen has its own brand color.
- The result of a save is shown in a bar at the bottom of the export window. In the list it was out of view on an iPad.

Requested later the same day: skip the iPad tests. The app still supports iPad, but the simulator tests run on an iPhone only. Changes to the layout need a look on an iPad.

## 2026-12-26, random frames

Requested: randomize frames, not only predefined ones.

Chosen:
- Of four random frames, the one that shows people and places best is used.
- A larger collage gets straight random cells only, because a slant or a curve would cut into the photos of the collages inside.
- A random frame is kept for its collage only. It is not added to the list of frames for other collages.
