# Architecture

```
Photos / Files -> Importer -> AssetStore -> Analyzer (Vision) -> PhotoInfo
                                                                   |
 CollageKit:  Sorter -> AutoLayout + AutoFrame -> Project -> Scene -> Renderer -> screen, export
```

## CollageKit (`ios/CollageKit`, Foundation only)
- `Geometry`: points, boxes, paths of lines and cubic curves, line cuts, curve intersections.
- `Frames`: each frame returns cells in unit space for an aspect ratio. The separators are found from the cells: an edge with another cell on its far side is a separator. Drawing them as strokes keeps every inline border the same width, on straight and curved cuts, and leaves the canvas edge clean.
- `RandomFrame`: frames made from a seed. The id (`random-cells-shape-seed`) is all that is saved, so the drawing code must keep giving the same cells for an id.
- `Document`: `Project` holds a `Collage`; a `Collage` holds slots; a slot is empty, a photo or a nested `Collage` (two levels at most). Photos that no longer fit wait in the project's tray.
- `Scene`: turns a project and a pixel size into an ordered list of drawing operations. Preview, export and hit testing all use it.
- `AutoFrame`: searches zoom and position. `AutoLayout`: cost matrix, Hungarian assignment, ranked frames.
- `Sorter`: quality filters, duplicates, average-linkage grouping, relations between groups. `Tuning` holds every threshold.
- `Gallery`: splits a whole library into events by time, sorts each, and tries the leftovers against each other.
- `Tone`: Lab statistics, shared target, lookup table with limits and skin protection.
- `Measure`: tone, sharpness, exposure and image hash from raw pixels.

## App (`ios/Collage`)
SwiftUI and Observation. `ProjectStore` saves JSON projects; `AssetStore` keeps one re-encoded copy of each imported photo in Application Support. Files that no project uses are removed at launch, but only when every project could be read. `Analyzer` runs each Vision request on its own, so one that is unavailable (as in the simulator) leaves the rest working. `Library` reads the photo library for the whole gallery mode: photos stay linked (`ph:` files) until their collage is opened, and what was measured is kept in Caches. `Renderer` draws a `Scene` with Core Graphics.

## Security and privacy
No network code. The Photos picker runs out of process and needs no library access; saving asks for add-only permission. Only the whole gallery mode asks to read the library, when the user starts it. Files are stored with complete file protection.
