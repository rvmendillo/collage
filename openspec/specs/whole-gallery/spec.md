# whole-gallery Specification

## Purpose

Make collages from the whole photo library, on the device, without changing the library.

## Requirements

### Requirement: Collages of the whole gallery
The system SHALL look through the photos the user allows, on the device, and offer collages for each day or trip.

#### Scenario: Stop early
- **WHEN** the user stops the scan
- **THEN** collages are offered from the photos looked at so far

#### Scenario: Access refused
- **WHEN** the user refuses access to the library
- **THEN** the app says so and links to Settings, and the other modes keep working

### Requirement: The library is only read
The system SHALL NOT change or delete anything in the photo library, and SHALL ask for read access only when the user starts this mode.

#### Scenario: Other modes
- **WHEN** the user picks photos in any other mode
- **THEN** no library access is asked for
