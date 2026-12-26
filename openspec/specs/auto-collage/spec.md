# auto-collage Specification

## Purpose

Turn any selection of photos into matching collages that keep people and places visible, with the last word for the user.

## Requirements

### Requirement: Subjects and background visible
The system SHALL crop each photo so that faces and bodies are inside the cell and background remains visible.

#### Scenario: Slanted cell
- **WHEN** a face would cross a slanted border
- **THEN** the photo is moved or assigned to another cell so that the face is whole

### Requirement: Smart sorting
The system SHALL sort any selection into matching collages, related collages of one larger collage, separate collages, and photos set aside with a reason.

#### Scenario: Nothing lost
- **WHEN** any selection is sorted
- **THEN** every photo is in exactly one collage or in the set-aside list

### Requirement: The user decides
The system SHALL let the user overrule every sorting decision before collages are made.

#### Scenario: Restore
- **WHEN** the user moves a photo that was set aside into a collage
- **THEN** it is used in that collage
