#!/bin/zsh
set -euo pipefail

ROOT="${0:A:h:h}"
cd "${ROOT}"

swift build
swift run JobSearchValidation

if xcodebuild -version >/dev/null 2>&1; then
  swift test
  xcodegen generate
  xcodebuild test \
    -project JobSearchAssistant.xcodeproj \
    -scheme JobSearchAssistant \
    -destination 'platform=macOS' \
    -derivedDataPath DerivedData
else
  echo "Skipped XCTest/UI tests: full Xcode is not installed or selected." >&2
fi

