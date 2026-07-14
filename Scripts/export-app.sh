#!/bin/zsh
set -euo pipefail

ROOT="${0:A:h:h}"
ARCHIVE_PATH="${1:-${ROOT}/build/JobSearchAssistant.xcarchive}"
EXPORT_PATH="${2:-${ROOT}/build/export}"

if ! xcodebuild -version >/dev/null 2>&1; then
  echo "Full Xcode is required to export the app." >&2
  exit 2
fi

rm -rf "${EXPORT_PATH}"
xcodebuild -exportArchive \
  -archivePath "${ARCHIVE_PATH}" \
  -exportPath "${EXPORT_PATH}" \
  -exportOptionsPlist "${ROOT}/Config/ExportOptions.plist"

APP_PATH="${EXPORT_PATH}/Job Search Assistant.app"
codesign --verify --deep --strict --verbose=2 "${APP_PATH}"
spctl --assess --type execute --verbose=2 "${APP_PATH}"

