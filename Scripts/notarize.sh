#!/bin/zsh
set -euo pipefail

ARTIFACT="${1:?Pass the DMG path to notarize}"
PROFILE="${NOTARYTOOL_PROFILE:?Set NOTARYTOOL_PROFILE to an operator-created Keychain profile}"

xcrun notarytool submit "${ARTIFACT}" --keychain-profile "${PROFILE}" --wait
xcrun stapler staple "${ARTIFACT}"
xcrun stapler validate "${ARTIFACT}"
spctl --assess --type open --context context:primary-signature --verbose=2 "${ARTIFACT}"

