---
title: Random frames
status: built
route: oneshot
baseline_revision: 050952b4c50797e8cf8d077f7a1893eacfcb6cfc
review: quick
review_source: pinned
lenses_ran: [quick]
---
<frozen-after-approval>

## Intent
Allow randomizing frames and not just predefined frames (story 2-2-random-frames).

</frozen-after-approval>

## Implementation Notes
- The id of a random frame holds the number of cells, the canvas shape and a seed. Projects, preview and export find the frame by id, so none of them had to change.
- Curved frames are straight cuts bent by one smooth map of the canvas. Neighbors share the same points, so there are no gaps.
- Of four random frames, the one that shows the photos best is used.
- The coding started before this plan was written.
- The quick review ran inline, without a subagent, because the user has not asked for subagents.

## Verification
- `swift test` in `ios/CollageKit`, and the random sheet checked by eye
- `openspec validate --all --strict`
- The `ios` workflow, with the `random-frame` and `auto-random` screenshots checked by eye

## Review Triage Log
- Slanted or curved outer cells cut into nested collages, which do not know the shape of their cell: high, fixed. Collages that hold collages get straight cells only.
- A collage of one photo would get an empty cell in the automatic modes: medium, fixed. One cell stays as it is, and the button is off.
- Three buttons may not fit under a small gallery tile, nor two buttons and the menu in a narrow panel: medium, fixed with no extra spacing and a second row.
- Curves made of short lines show corners in a large export: false. At 2160 pixels a line leaves the curve by less than half a pixel.
- Round corners fail on curves made of short lines: false. The renderer rounds with strokes of the whole path, not corner by corner.
- Random resets crops the user made by hand: low, rejected. Best fit does the same, and undo brings them back.
- No test pressed the dice of Whole gallery: medium, fixed with a step in `testWholeGallery`.

The full review (`bmad-review` adversarial, then the lenses of `bmad-code-review`) also ran inline, over the changes since `0af3070`: photo access, skin colors, branding, the save bar and the test workflow. It found nothing more to fix.
