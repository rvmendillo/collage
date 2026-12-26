# editing Specification

## Purpose

Bring photos in, change a collage by hand without losing anything, and export it.

## Requirements

### Requirement: Import from Photos and Files
The system SHALL import several images at once from Photos and Files.

#### Scenario: One bad file
- **WHEN** one of the chosen files cannot be read
- **THEN** the other photos load and the failed one is named

### Requirement: Editing with undo
The system SHALL let the user pan, zoom, swap and replace photos and change the frame, size and style, and undo each change.

#### Scenario: Fewer cells
- **WHEN** the user picks a frame with fewer cells than photos
- **THEN** the extra photos wait in the tray

### Requirement: Export
The system SHALL export the collage at its exact pixel size, or twice that, without location metadata.

#### Scenario: Same as preview
- **WHEN** a collage is exported
- **THEN** it is drawn from the same scene as the preview
