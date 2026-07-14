# Release and DMG workflow

Release builds require full Xcode. Developer ID distribution additionally requires a paid Apple Developer account, registered identifiers, App Group and Keychain entitlements, a Developer ID Application certificate, and notarization credentials.

Use `Scripts/archive.sh` and `Scripts/create-dmg.sh`. Signing credentials must be supplied through the operator's Keychain or ignored local configuration; they must never be committed.

Unsigned development DMGs are allowed but must be labeled as unnotarized and may trigger Gatekeeper warnings. True closed-app scheduling is accepted only after the signed helper has been tested outside Xcode.

