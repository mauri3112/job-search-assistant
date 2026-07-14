#!/bin/zsh
set -euo pipefail

ROOT="${0:A:h:h}"
cd "${ROOT}"

swift build
swift run JobSearchValidation
./Scripts/typecheck-native.sh
swiftc -frontend -parse Tests/**/*.swift AppTests/**/*.swift AppUITests/**/*.swift

if xcodebuild -version >/dev/null 2>&1; then
  swift test
  xcodegen generate
  xcodebuild test \
    -project JobSearchAssistant.xcodeproj \
    -scheme JobSearchAssistant \
    -destination 'platform=macOS' \
    -derivedDataPath DerivedData \
    -skip-testing:JobSearchAssistantUITests \
    CODE_SIGN_IDENTITY=- \
    CODE_SIGNING_REQUIRED=NO \
    CODE_SIGN_ENTITLEMENTS=
  echo "UI tests compiled but not executed: running them requires Apple Development signing."
else
  echo "Skipped XCTest/UI tests: full Xcode is not installed or selected." >&2
fi
