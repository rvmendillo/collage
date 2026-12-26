# larger-collage Specification

## Purpose

Compose several collages into one larger collage, each with its own frame and photos.

## Requirements

### Requirement: Nested collages
The system SHALL let a slot hold a collage, two levels at most.

#### Scenario: Third level
- **WHEN** a collage that holds collages is placed in a slot
- **THEN** the system refuses it
