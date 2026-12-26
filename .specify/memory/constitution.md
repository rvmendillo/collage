# Collage Constitution

Rules every change must meet. A plan, spec or task list that breaks one of these is wrong and is changed before any code is written.

## Core Principles

### I. Photos stay on the device (NON-NEGOTIABLE)
Photos, and everything measured from them (faces, similarity, colors, dates), are processed and stored on the device only. The app makes no network requests and has no third-party SDKs. Exports carry no location or camera metadata.

### II. No personal photos in the repository (NON-NEGOTIABLE)
The repository is public. Tests, screenshots and docs use generated images only.

### III. A photo is never lost
The app never changes or deletes anything in the user's photo library. Every photo the user picks is either placed in a collage or listed, with the reason, where the user can bring it back. An import that fails for one photo keeps the others and names the one that failed.

### IV. What you see is what you export
Preview and export draw the same scene with the same code.

### V. Logic is pure and tested
Frames, documents, framing, sorting and color live in `ios/CollageKit`, use Foundation only, and are tested on Linux and macOS in the same change.

### VI. Automatic, then editable
Anything the automatic mode decides (group, frame, crop, look) can be changed by hand and undone.

### VII. Accessible in both orientations
iPhone and iPad, portrait and landscape, VoiceOver labels, tap targets of 44 pt or more, Dynamic Type.

## Process

- **BMAD** owns the product level: PRD, architecture, epics and stories (`docs/`, `_bmad-output/`), the build and the reviews.
- **OpenSpec** owns each change (`openspec/changes/<id>/`) and the living specs (`openspec/specs/`).
- **Spec Kit** owns this constitution, and the spec, plan and tasks flow for a feature too large for one OpenSpec change (`specs/`).

## Release gates

`swift test` in `ios/CollageKit`, the `ios` workflow (tests, simulator tests, IPA), `openspec validate --all --strict`, CHANGELOG and decisions updated.

**Version**: 1.0.0 | **Ratified**: 2026-12-26 | **Last Amended**: 2026-12-26
