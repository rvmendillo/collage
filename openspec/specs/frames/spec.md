# frames Specification

## Purpose

Frames give a collage its cells: which shapes there are, how they fill the canvas, and where the borders run.

## Requirements

### Requirement: Creative frames
The system SHALL offer frames for 1 to 11 photos whose cells fill the canvas or form a shape on the background.

#### Scenario: Full frame
- **WHEN** a full frame is laid out at any offered size
- **THEN** every point of the canvas is in exactly one cell

### Requirement: Inline borders
The system SHALL draw borders only between cells, white by default, with one width.

#### Scenario: Canvas edge
- **WHEN** a collage is drawn with the default style
- **THEN** no border runs along the canvas edge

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
