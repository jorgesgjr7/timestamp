#!/bin/bash
# Compila o TimeStamp e gera TimeStamp.app (app de barra de menus, sem ícone no Dock).
set -euo pipefail
cd "$(dirname "$0")"

APP="TimeStamp.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"

swiftc -parse-as-library -O -target arm64-apple-macosx13.0 \
  Sources/*.swift -o "$APP/Contents/MacOS/TimeStamp" 2>&1 || \
swiftc -parse-as-library -O Sources/*.swift -o "$APP/Contents/MacOS/TimeStamp"

# Design assets exported from Figma (SVG) travel inside the app bundle.
mkdir -p "$APP/Contents/Resources"
cp Assets/* "$APP/Contents/Resources/"

cat > "$APP/Contents/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>TimeStamp</string>
  <key>CFBundleDisplayName</key><string>TimeStamp</string>
  <key>CFBundleIdentifier</key><string>com.local.timestamp</string>
  <key>CFBundleExecutable</key><string>TimeStamp</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
</dict></plist>
EOF

codesign --force --sign - "$APP" >/dev/null 2>&1 || true
echo "OK: $(pwd)/$APP"
