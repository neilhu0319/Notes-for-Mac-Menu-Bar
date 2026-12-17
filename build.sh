#!/bin/bash
# Builds MenubarNotes.app from the Swift package (no Xcode needed).
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release

APP=MenubarNotes.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp .build/release/MenubarNotes "$APP/Contents/MacOS/"

# Info.plist tells macOS what the app is. LSUIElement=true -> no Dock icon, menu bar only.
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>MenubarNotes</string>
  <key>CFBundleIdentifier</key><string>local.menubarnotes</string>
  <key>CFBundleExecutable</key><string>MenubarNotes</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
</dict></plist>
PLIST

# Ad-hoc signature so Apple Silicon will run it locally.
codesign --force --sign - "$APP"
echo "Built $(pwd)/$APP"
