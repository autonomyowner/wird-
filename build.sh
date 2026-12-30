#!/bin/zsh
# Builds Wird.app, with its widgets, next to this script. Needs Xcode. Run: ./build.sh
set -e
cd "${0:A:h}"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
if ! xcodebuild -project Wird.xcodeproj -scheme Wird -configuration Release -derivedDataPath "$TMP/dd" \
  -destination 'generic/platform=macOS' ONLY_ACTIVE_ARCH=NO ARCHS="$(uname -m)" build > "$TMP/log" 2>&1; then
  grep -E "error:|warning: .*Wird" "$TMP/log" || tail -30 "$TMP/log"
  exit 1
fi
rm -rf Wird.app
ditto "$TMP/dd/Build/Products/Release/Wird.app" Wird.app
codesign --verify --deep --strict Wird.app
echo "Built $PWD/Wird.app"
