# Release and DMG workflow

Release builds require full Xcode. Developer ID distribution additionally requires a paid Apple Developer account, registered identifiers, App Group and Keychain entitlements, a Developer ID Application certificate, and notarization credentials.

Use `Scripts/release.sh` for the complete lint, test, archive, export, and DMG flow. Signing credentials must be supplied through the operator's Keychain or ignored local configuration; they must never be committed.

For a local unsigned artifact after full Xcode is installed:

```sh
UNSIGNED_BUILD=1 ./Scripts/release.sh
```

This produces `build/export/Job Search Assistant.app` and `dist/Job-Search-Assistant-unnotarized.dmg`. Background scheduling is not accepted for that artifact.

For Developer ID distribution, set the development team in an uncommitted `Config/Local.xcconfig`, configure the App Group and Keychain identifiers in the developer portal, and store notarization credentials in Keychain:

```sh
NOTARYTOOL_PROFILE=job-search-assistant ./Scripts/release.sh
```

The signed flow verifies the app with `codesign` and `spctl`, submits the DMG with `notarytool`, staples it, and validates the staple.

Unsigned development DMGs are allowed but must be labeled as unnotarized and may trigger Gatekeeper warnings. True closed-app scheduling is accepted only after the signed helper has been tested outside Xcode.
