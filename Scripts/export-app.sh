#!/bin/zsh
set -euo pipefail

ROOT="${0:A:h:h}"
ARCHIVE_PATH="${1:-${ROOT}/build/JobSearchAssistant.xcarchive}"
EXPORT_PATH="${2:-${ROOT}/build/export}"

if ! xcodebuild -version >/dev/null 2>&1; then
  echo "Full Xcode is required to export the app." >&2
  exit 2
fi

APP_PATH="${EXPORT_PATH}/Job Search Assistant.app"
rm -rf "${EXPORT_PATH}"
mkdir -p "${EXPORT_PATH}"
if [[ "${UNSIGNED_BUILD:-0}" == "1" ]]; then
  SOURCE_APP="${ARCHIVE_PATH}/Products/Applications/Job Search Assistant.app"
  [[ -d "${SOURCE_APP}" ]] || { echo "Archived app not found: ${SOURCE_APP}" >&2; exit 2; }
  ditto "${SOURCE_APP}" "${APP_PATH}"
  echo "Exported unsigned app: ${APP_PATH}"
else
  xcodebuild -exportArchive \
    -archivePath "${ARCHIVE_PATH}" \
    -exportPath "${EXPORT_PATH}" \
    -exportOptionsPlist "${ROOT}/Config/ExportOptions.plist"
  codesign --verify --deep --strict --verbose=2 "${APP_PATH}"
  spctl --assess --type execute --verbose=2 "${APP_PATH}"
fi
