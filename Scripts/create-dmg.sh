#!/bin/zsh
set -euo pipefail

ROOT="${0:A:h:h}"
APP_PATH="${1:-${ROOT}/build/JobSearchAssistant.xcarchive/Products/Applications/Job Search Assistant.app}"
DMG_PATH="${2:-${ROOT}/dist/Job-Search-Assistant-unnotarized.dmg}"

if [[ ! -d "${APP_PATH}" ]]; then
  echo "App not found: ${APP_PATH}" >&2
  exit 2
fi

STAGING="$(mktemp -d)"
trap 'rm -rf "${STAGING}"' EXIT
mkdir -p "${ROOT}/dist"
ditto "${APP_PATH}" "${STAGING}/Job Search Assistant.app"
ln -s /Applications "${STAGING}/Applications"
rm -f "${DMG_PATH}"
hdiutil create -volname "Job Search Assistant" -srcfolder "${STAGING}" -ov -format UDZO "${DMG_PATH}"
shasum -a 256 "${DMG_PATH}" > "${DMG_PATH}.sha256"
echo "Created unnotarized DMG: ${DMG_PATH}"

