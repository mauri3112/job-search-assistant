#!/bin/zsh
set -euo pipefail

ROOT="${0:A:h:h}"
cd "${ROOT}"

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "Skipped native target type-check: macOS is required." >&2
  exit 0
fi

SDKROOT="$(xcrun --sdk macosx --show-sdk-path)"
ARCH="$(uname -m)"
MODULES="${ROOT}/.build/${ARCH}-apple-macosx/debug/Modules"
GRDB_MODULE_MAP="${ROOT}/.build/checkouts/GRDB.swift/Sources/GRDBSQLite/module.modulemap"

if [[ ! -d "${MODULES}" ]]; then
  echo "Swift package modules are missing; run swift build first." >&2
  exit 2
fi

common=(
  -typecheck
  -parse-as-library
  -warnings-as-errors
  -strict-concurrency=complete
  -target "${ARCH}-apple-macosx14.0"
  -sdk "${SDKROOT}"
  -I "${MODULES}"
)
if [[ -f "${GRDB_MODULE_MAP}" ]]; then
  common+=(-Xcc "-fmodule-map-file=${GRDB_MODULE_MAP}")
fi

swiftc "${common[@]}" -module-name JobSearchAssistant App/**/*.swift
swiftc "${common[@]}" -module-name JobSearchAssistantScheduler Scheduler/*.swift
echo "Native application and scheduler source type-check passed."
