# Job Search Assistant

Job Search Assistant is a local-first native macOS application for building a structured professional profile, discovering and evaluating public job listings, and preparing application files under explicit user control.

The application never submits job applications, fills forms, bypasses access restrictions, or generates letters during job search.

## Current development status

The repository contains the native application, login-item helper, reusable package modules, migrations, protected prompts, tests, CI, and release tooling. Command Line Tools can build and validate the reusable package; full Xcode is required to execute XCTest/UI schemes, archive the application, and produce the DMG.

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

Without full Xcode, `Scripts/test.sh` still builds the package, runs the persistence/security validation executable, and strictly type-checks both native targets against the macOS SDK. With full Xcode, it also runs package and native app tests and compiles the UI-test target. Executing UI tests requires Apple Development signing.

The API key is entered in the app and stored only in macOS Keychain. Do not place it in environment files for ordinary app use.

## Privacy

Imported files are copied into managed local storage and originals are never modified. SQLite and managed documents remain on the Mac. Selected extracted content is sent to OpenAI only after the user starts an AI operation. API requests set `store: false`.

See [Docs/PRIVACY.md](Docs/PRIVACY.md), [Docs/ARCHITECTURE.md](Docs/ARCHITECTURE.md), [Docs/OPENAI_SETUP.md](Docs/OPENAI_SETUP.md), [Docs/SCHEDULING.md](Docs/SCHEDULING.md), [Docs/RELEASE.md](Docs/RELEASE.md), [Docs/TROUBLESHOOTING.md](Docs/TROUBLESHOOTING.md), and [Docs/KNOWN_LIMITATIONS.md](Docs/KNOWN_LIMITATIONS.md).

## Release

```sh
# Unsigned local artifact after installing full Xcode
UNSIGNED_BUILD=1 ./Scripts/release.sh

# Signed and notarized Developer ID artifact
NOTARYTOOL_PROFILE=job-search-assistant ./Scripts/release.sh
```

The second path additionally requires an Apple Developer team, registered identifiers/entitlements, a Developer ID Application certificate, and a `notarytool` Keychain profile.

## License

Job Search Assistant is available under the [MIT License](LICENSE).
