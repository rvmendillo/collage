# Project rules

- Implementation: always through BMAD (`bmad-build`). Spec Kit and OpenSpec give the rules and the change; BMAD builds it.
- Code review: BMAD only: `bmad-review` (adversarial) first, then the full `bmad-code-review`. Do not use the Claude `code-review` skill (low or max).
- The app supports iPhone and iPad, portrait and landscape.
- This repository is public. Never commit a personal photo; tests and docs use generated images only.
- Logic goes in `ios/CollageKit` (pure Swift, tested on Linux with `swift test`). `ios/Collage` holds only UI and Apple frameworks.
- Change process: `docs/process.md`.
