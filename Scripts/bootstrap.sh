#!/bin/zsh
set -euo pipefail

ROOT="${0:A:h:h}"
cd "${ROOT}"

if ! command -v xcodegen >/dev/null 2>&1; then
  echo "XcodeGen 2.45.4 is required. Install it with: brew install xcodegen" >&2
  exit 1
fi

if [[ "$(xcodegen version)" != "Version: 2.45.4" ]]; then
  echo "Warning: expected XcodeGen 2.45.4; found $(xcodegen version)" >&2
fi

swift package resolve
xcodegen generate

if ! xcodebuild -version >/dev/null 2>&1; then
  echo "Swift package and Xcode project are ready, but full Xcode is not installed or selected." >&2
  echo "Install Xcode, then run: sudo xcode-select -s /Applications/Xcode.app/Contents/Developer" >&2
  exit 2
fi

xcodebuild -resolvePackageDependencies -project JobSearchAssistant.xcodeproj -scheme JobSearchAssistant

