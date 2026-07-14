#!/bin/zsh
set -euo pipefail

ROOT="${0:A:h:h}"
cd "${ROOT}"

./Scripts/lint.sh
./Scripts/test.sh
./Scripts/archive.sh
./Scripts/export-app.sh
DMG_PATH="${ROOT}/dist/Job-Search-Assistant.dmg"
if [[ "${UNSIGNED_BUILD:-0}" == "1" ]]; then
  DMG_PATH="${ROOT}/dist/Job-Search-Assistant-unnotarized.dmg"
fi
./Scripts/create-dmg.sh "${ROOT}/build/export/Job Search Assistant.app" "${DMG_PATH}"
if [[ -n "${NOTARYTOOL_PROFILE:-}" ]]; then
  if [[ "${UNSIGNED_BUILD:-0}" == "1" ]]; then
    echo "An unsigned build cannot be notarized." >&2
    exit 2
  fi
  ./Scripts/notarize.sh "${DMG_PATH}"
else
  echo "NOTARYTOOL_PROFILE is unset; the DMG remains unnotarized." >&2
fi
