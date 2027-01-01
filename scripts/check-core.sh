#!/usr/bin/env bash
# Every check that runs on Linux: style, borders, tests and the command line tool.
set -euo pipefail
cd "$(dirname "$0")/.."

swift format lint --strict --recursive BijouCore/Package.swift BijouCore/Sources BijouCore/Tests cli/Package.swift cli/Sources App Player
if grep -rnE '^ *(@[a-zA-Z_]+ +)*import +(FoundationNetworking|Network|SwiftUI|UIKit|AVFoundation|AetherEngine)' BijouCore/Sources; then
  echo "BijouCore only decides: no UI, networking or Apple-only frameworks" >&2
  exit 1
fi
swift test --package-path BijouCore
swift build --package-path cli
cli/.build/debug/bijou --version
