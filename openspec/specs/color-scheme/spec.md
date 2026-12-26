# color-scheme Specification

## Purpose

Let the photos of one collage, or of all collages, share one color scheme.

## Requirements

### Requirement: One color scheme
The system SHALL grade photos toward one look per collage, or one look for all collages.

#### Scenario: All collages
- **WHEN** the scope is all collages
- **THEN** photos in every collage, nested or separate, share one target

### Requirement: Borders keep their color
The system SHALL NOT change border or background colors when it applies a color scheme.

#### Scenario: White border
- **WHEN** a color scheme is on
- **THEN** a white border stays white
