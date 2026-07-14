#!/bin/zsh
set -euo pipefail

ROOT="${0:A:h:h}"
cd "${ROOT}"

if ! xcodebuild -version >/dev/null 2>&1; then
  echo "Full Xcode is required to archive the app." >&2
  exit 2
fi

xcodegen generate
mkdir -p build
arguments=(
  archive
  -project JobSearchAssistant.xcodeproj
  -scheme JobSearchAssistant
  -configuration Release
  -archivePath build/JobSearchAssistant.xcarchive
)
if [[ "${UNSIGNED_BUILD:-0}" == "1" ]]; then
  arguments+=(CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO)
fi
xcodebuild "${arguments[@]}"
