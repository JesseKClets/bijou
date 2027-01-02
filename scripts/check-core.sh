#!/usr/bin/env bash
# Every check that runs on Linux: style, borders, tests and the command line tool.
set -euo pipefail
cd "$(dirname "$0")/.."

swift format lint --strict --recursive BijouCore/Package.swift BijouCore/Sources BijouCore/Tests cli/Package.swift cli/Sources BijouPlayer/Package.swift BijouPlayer/Sources BijouPlayer/Tests App RemoteTests
if grep -rnE '^ *(@[a-zA-Z_]+ +)*import +(FoundationNetworking|Network|SwiftUI|UIKit|AVFoundation|AetherEngine|GameController|AVKit|Combine)' BijouCore/Sources BijouPlayer/Sources/PlayerRules; then
  echo "BijouCore and PlayerRules only decide: no UI, networking or Apple-only frameworks" >&2
  exit 1
fi
if grep -rn 'BijouCore' BijouPlayer --include=*.swift --exclude-dir=.build; then
  echo "The player knows nothing about the rest of Bijou" >&2
  exit 1
fi
swift test --package-path BijouPlayer
swift test --package-path BijouCore
swift build --package-path cli
cli/.build/debug/bijou --version
