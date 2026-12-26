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
