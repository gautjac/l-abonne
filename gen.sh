#!/usr/bin/env bash
# Regenerate LAbonne.xcodeproj from project.yml (the .xcodeproj is committed but derived).
# Requires XcodeGen: brew install xcodegen
set -euo pipefail
cd "$(dirname "$0")"
xcodegen generate
echo "Generated LAbonne.xcodeproj — build with:"
echo "  xcodebuild -project LAbonne.xcodeproj -scheme LAbonne -destination 'generic/platform=iOS Simulator' build CODE_SIGNING_ALLOWED=NO"
