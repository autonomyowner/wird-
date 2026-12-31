#!/bin/zsh
# Builds dist/Wird.dmg for Apple silicon and Intel Macs. Needs Xcode. Run: ./release.sh
set -e
cd "${0:A:h}"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
# No injected entitlements: they would leave the debugging one (get-task-allow) in a public build.
if ! xcodebuild -project Wird.xcodeproj -scheme Wird -configuration Release -derivedDataPath "$TMP/dd" \
  -destination 'generic/platform=macOS' ONLY_ACTIVE_ARCH=NO ARCHS="arm64 x86_64" \
  CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO build > "$TMP/log" 2>&1; then
  grep -E "error:|warning: .*Wird" "$TMP/log" || tail -30 "$TMP/log"
  exit 1
fi
mkdir "$TMP/dmg"
APP="$TMP/dmg/Wird.app"
ditto "$TMP/dd/Build/Products/Release/Wird.app" "$APP"
codesign --verify --deep --strict "$APP"
lipo "$APP/Contents/MacOS/Wird" -verify_arch arm64 x86_64
lipo "$APP/Contents/PlugIns/WirdWidget.appex/Contents/MacOS/WirdWidget" -verify_arch arm64 x86_64
ln -s /Applications "$TMP/dmg/Applications"
mkdir -p dist
hdiutil create -volname Wird -srcfolder "$TMP/dmg" -fs HFS+ -format UDZO -ov -quiet "dist/Wird.dmg"
echo "Built $PWD/dist/Wird.dmg"
