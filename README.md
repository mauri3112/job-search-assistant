# Job Search Assistant

Job Search Assistant is a local-first native macOS application for building a structured professional profile, discovering and evaluating public job listings, and preparing application files under explicit user control.

The application never submits job applications, fills forms, bypasses access restrictions, or generates letters during job search.

## Current development status

The repository is under active implementation. The reusable Swift package can be built with the Swift toolchain; the native application and scheduler require full Xcode.

## Requirements

- macOS 14 or newer
- Swift 6.2 or newer
- Full Xcode for app, UI tests, signing, and DMG work
- XcodeGen 2.45.4
- A user-owned OpenAI API key for opt-in live AI operations

## Quick start

```sh
./Scripts/bootstrap.sh
./Scripts/test.sh
./Scripts/lint.sh
```

The API key is entered in the app and stored only in macOS Keychain. Do not place it in environment files for ordinary app use.

## Privacy

Imported files are copied into managed local storage and originals are never modified. SQLite and managed documents remain on the Mac. Selected extracted content is sent to OpenAI only after the user starts an AI operation. API requests set `store: false`.

See [Docs/PRIVACY.md](Docs/PRIVACY.md), [Docs/ARCHITECTURE.md](Docs/ARCHITECTURE.md), [Docs/RELEASE.md](Docs/RELEASE.md), [Docs/TROUBLESHOOTING.md](Docs/TROUBLESHOOTING.md), and [Docs/KNOWN_LIMITATIONS.md](Docs/KNOWN_LIMITATIONS.md).
