# branding Specification

## Purpose

Give the app one recognizable look, and keep it out of the user's collages.

## Requirements

### Requirement: One brand mark
The system SHALL show the same mark, three slanted panes with white inline borders, as the app icon, on the launch screen and at the top of the home screen.
#### Scenario: Home screen
- **WHEN** the home screen opens
- **THEN** the mark and the name Collage are at the top, and VoiceOver reads the name as a heading
#### Scenario: Dark and tinted icons
- **WHEN** the user chooses dark or tinted icons in iOS
- **THEN** the app shows its own version for that choice

### Requirement: Exports carry no brand
The system SHALL NOT add a logo or a watermark to an exported collage.
#### Scenario: Export
- **WHEN** a collage is exported
- **THEN** it contains only the user's photos, borders and background
