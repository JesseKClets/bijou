#!/usr/bin/env bash
# Generates Bijou.xcodeproj on a Mac runner, with a pinned XcodeGen and pinned packages.
set -euo pipefail
zip="$RUNNER_TEMP/xcodegen.zip"
curl -fsSL --retry 3 -o "$zip" "https://github.com/yonaskolb/XcodeGen/releases/download/$XCODEGEN_VERSION/xcodegen.zip"
echo "$XCODEGEN_SHA256  $zip" | shasum -a 256 -c
unzip -q "$zip" -d "$RUNNER_TEMP"
"$RUNNER_TEMP/xcodegen/bin/xcodegen" generate
mkdir -p Bijou.xcodeproj/project.xcworkspace/xcshareddata/swiftpm
cp Package.resolved Bijou.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/
