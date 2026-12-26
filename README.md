# Collage

A native iOS app that makes photo collages for social media: creative frames, collages inside collages, on-device auto-collage and one shared color look.

- [User guide](docs/user-guide.md)
- [Product requirements](docs/prd.md), [architecture](docs/architecture.md), [epics](docs/epics.md), [brand](docs/brand.md), [decisions](docs/decisions.md)
- [How changes are made](docs/process.md): BMAD, with OpenSpec and the Spec Kit constitution

## Build

```bash
cd ios/CollageKit && swift test          # the engine, on Linux or macOS
cd ios && xcodegen generate              # the Xcode project (Xcode 26, brew install xcodegen)
```

Photos never leave the device, and no personal photo belongs in this repository.
