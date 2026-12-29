#!/bin/sh
# Builds dist/Mooring.app (Apple silicon + Intel, signed ad hoc) and the installer dist/Mooring-<version>.dmg.
set -e
cd "$(dirname "$0")/.."
NAME=Mooring
ID=com.ertanusta.mooring
VERSION=0.2.0

app="dist/$NAME.app"
rm -rf "$app"
mkdir -p build "$app/Contents/MacOS" "$app/Contents/Resources"
cp "assets/$NAME.icns" "$app/Contents/Resources/"
for arch in arm64 x86_64; do
  swiftc -swift-version 6 -Osize -whole-module-optimization -target "$arch-apple-macos13.0" \
    Sources/Core/*.swift Sources/App/*.swift -o "build/$NAME-$arch" &
  pids="$pids $!"
done
for pid in $pids; do wait "$pid"; done
lipo -create "build/$NAME-arm64" "build/$NAME-x86_64" -output "$app/Contents/MacOS/$NAME"
strip -x "$app/Contents/MacOS/$NAME"
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleExecutable</key><string>$NAME</string>
  <key>CFBundleIconFile</key><string>$NAME</string>
  <key>CFBundleIdentifier</key><string>$ID</string>
  <key>CFBundleName</key><string>$NAME</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
</dict></plist>
PLIST
codesign --force --sign - "$app"

# To install, drag the app onto the Applications folder.
dmg="dist/$NAME-$VERSION.dmg"
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
ditto "$app" "$stage/$NAME.app"
ln -s /Applications "$stage/Applications"
hdiutil create -quiet -ov -volname "$NAME $VERSION" -srcfolder "$stage" -format UDZO "$dmg"
echo "Ready: $app and $dmg"
