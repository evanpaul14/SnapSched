# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Build setup

This project uses [XcodeGen](https://github.com/yonaskolb/XcodeGen) — `SnapSched.xcodeproj` is generated and should not be edited directly. Always regenerate after changing `project.yml`:

```bash
brew install xcodegen   # first time only
xcodegen generate
open SnapSched.xcodeproj
```

Build and test from the command line:

```bash
# Build
xcodebuild build -project SnapSched.xcodeproj -scheme SnapSched -destination 'generic/platform=iOS'

# Run all tests
xcodebuild test -project SnapSched.xcodeproj -scheme SnapSched -destination 'platform=iOS Simulator,name=iPhone 16'

# Run a single test by name
xcodebuild test -project SnapSched.xcodeproj -scheme SnapSched \
  -destination 'platform=iOS Simulator,name=iPhone 16' \
  -only-testing:SnapSchedTests/CalendarServiceTests/makeEventMapsFieldsCorrectly
```

> Foundation Models (`EventParserService`) requires a physical device with Apple Intelligence enabled (A17 Pro / M1+). It does not run in Simulator.

## Architecture

The app is a linear pipeline: **image → OCR → LLM → location → calendar sheet**.

`AppState` (`SnapSched/App/AppState.swift`) is the `@Observable` orchestrator. It owns all three service actors and drives the `NavigationPath` through states: `idle → processing → preview`. Errors pop the stack back to root.

### Pipeline stages

| Stage | Type | File |
|---|---|---|
| `OCRService.extractText(from:)` | `actor` | `SnapSched/Services/OCRService.swift` |
| `EventParserService.parseEvent(from:)` | `actor` | `SnapSched/Services/EventParserService.swift` |
| `LocationService.resolveAddress(for:)` | `static func` | `SnapSched/Services/LocationService.swift` |
| `CalendarService.makeEvent(from:)` | `actor` | `SnapSched/Services/CalendarService.swift` |

**OCRService** — Vision `VNRecognizeTextRequest` at `.accurate` level. Upscales images with short side < 1500 px before recognition; applies light unsharp mask post-upscale only.

**EventParserService** — Uses `FoundationModels` with a `@Generable` struct (`CalendarEventDetails`) for structured output. The system prompt includes today's date so the model can resolve relative dates. Post-processes the response: `clean()` converts LLM literal strings like `"nil"` / `"null"` to Swift `nil`; `crossMidnightAdjusted()` fixes end dates the model forgot to roll forward past midnight.

**LocationService** — `MKLocalSearch` geocoder. Called even when a full address is present, to get coordinates for `EKStructuredLocation` (so Calendar shows a map pin and travel time).

**CalendarService** — Builds an `EKEvent` from `ExtractedEvent` and presents `EKEventEditViewController`. Default duration is 1 hour when no end time was found.

### Share Extension handoff

`ShareViewController` (extension target) does no processing — it writes the image as a JPEG to the App Group container (`group.com.snapsched.shared`), stores a `PendingImagePayload` in shared `UserDefaults`, then opens `snapsched://process` via the responder chain trick (extensions can't call `UIApplication.shared.open` directly).

`AppState.handleOpenURL(_:)` picks this up on launch, reads the payload, deletes the file, and calls `process(image:)`.

### Shared code

`SnapSchedShared/SharedModels.swift` is compiled into **all three targets** (app, extension, tests). It contains `AppGroup` constants, `PendingImagePayload`, and `ExtractedEvent`. Keep this file free of UIKit/SwiftUI imports.

## Project configuration

- Targets and build settings live in `project.yml` (XcodeGen source of truth).
- Both `SnapSched` and `SnapSchedShareExtension` must share the `group.com.snapsched.shared` App Group entitlement — configured in `project.yml` under each target's `entitlements`.
- `CODE_SIGN_STYLE: Automatic` — set your development team in Xcode's Signing & Capabilities after generating the project.
- CI releases use `.github/workflows/release.yml` triggered by `v*.*.*` tags; `ExportOptions.plist` at repo root controls the export method.

## Testing

Tests use Swift Testing (`@Test`, `#expect`). `CalendarServiceTests` exercises `makeEvent(from:)` without requiring device hardware. `SharedModelsTests` covers `Codable` round-trips for shared models. No mocks for `OCRService` or `EventParserService` — those require physical hardware.
