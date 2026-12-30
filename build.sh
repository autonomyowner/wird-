#!/bin/zsh
# Builds Wird.app next to this script. Run: ./build.sh
set -e
cd "${0:A:h}"
APP=Wird.app
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/$APP/Contents/MacOS" "$TMP/$APP/Contents/Resources"
# The icon and the app don't depend on each other, so build them side by side.
( swiftc Tools/icon.swift -o "$TMP/icon" && "$TMP/icon" "$TMP/Wird.iconset" \
  && iconutil -c icns "$TMP/Wird.iconset" -o "$TMP/$APP/Contents/Resources/Wird.icns" ) &
ICON=$!
swiftc -O -wmo -target "$(uname -m)-apple-macosx14.0" Sources/*.swift -o "$TMP/$APP/Contents/MacOS/Wird"
wait $ICON
cat > "$TMP/$APP/Contents/Info.plist" <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>Wird</string>
<key>CFBundleIdentifier</key><string>com.dibaw.wird</string>
<key>CFBundleExecutable</key><string>Wird</string>
<key>CFBundleIconFile</key><string>Wird</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.1</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
P
codesign --force -s - "$TMP/$APP"
rm -rf "$APP"
mv "$TMP/$APP" "$APP"
echo "Built $PWD/$APP"
