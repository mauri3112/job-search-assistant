#!/bin/zsh
set -euo pipefail

ROOT="${0:A:h:h}"
cd "${ROOT}"

./Scripts/lint.sh
./Scripts/test.sh
./Scripts/archive.sh
./Scripts/export-app.sh
./Scripts/create-dmg.sh "${ROOT}/build/export/Job Search Assistant.app" "${ROOT}/dist/Job-Search-Assistant.dmg"
if [[ -n "${NOTARYTOOL_PROFILE:-}" ]]; then
  ./Scripts/notarize.sh "${ROOT}/dist/Job-Search-Assistant.dmg"
else
  echo "NOTARYTOOL_PROFILE is unset; the DMG remains unnotarized." >&2
fi
