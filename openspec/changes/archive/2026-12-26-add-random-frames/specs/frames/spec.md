## ADDED Requirements

### Requirement: Random frames
The system SHALL make a new frame for 2 to 11 photos on request: straight, slanted or curved cells that fill the canvas once, with no slivers.

#### Scenario: Randomize a collage
- **WHEN** the user taps Random
- **THEN** the collage gets a new frame, every photo stays in it, the borders keep their style, and undo in the editor brings the old frame back

#### Scenario: Saved and exported
- **WHEN** a collage with a random frame is saved, reopened or exported
- **THEN** it has the same cells as before

#### Scenario: Larger collage
- **WHEN** a collage that holds collages gets a random frame
- **THEN** its cells are straight, so that no photo in the collages inside is cut off by a slant or a curve
