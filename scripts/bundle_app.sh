#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PKG="$SCRIPT_DIR/.."
APP="$PKG/Dimwit.app"

echo "Building Dimwit (release, optimized for Apple Silicon)..."
CLANG_MODULE_CACHE_PATH=/tmp/dimwit-clang-cache \
  swift build --package-path "$PKG" -c release --disable-sandbox

BIN="$PKG/.build/release/Dimwit"
if [[ ! -f "$BIN" ]]; then
  echo "Error: Binary not found at $BIN"
  exit 1
fi

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

cp "$BIN" "$APP/Contents/MacOS/Dimwit"
cp "$PKG/Sources/Dimwit/Resources/sample_floorplan.json" "$APP/Contents/Resources/sample_floorplan.json"
if [[ -f "$PKG/Sources/Dimwit/Resources/AppIcon.icns" ]]; then
  cp "$PKG/Sources/Dimwit/Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
fi

cat > "$APP/Contents/Info.plist" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key>
  <string>en</string>
  <key>CFBundleExecutable</key>
  <string>Dimwit</string>
  <key>CFBundleIdentifier</key>
  <string>com.dimwit.app</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundleName</key>
  <string>Dimwit</string>
  <key>CFBundleDisplayName</key>
  <string>Dimwit</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>1.0</string>
  <key>CFBundleVersion</key>
  <string>1</string>
  <key>LSMinimumSystemVersion</key>
  <string>14.0</string>
  <key>NSHighResolutionCapable</key>
  <true/>
  <key>CFBundleIconFile</key>
  <string>AppIcon</string>
  <key>NSLocalNetworkUsageDescription</key>
  <string>Dimwit connects directly over your local Wi-Fi to your Lutron RadioRA 3 processor via LEAP.</string>
  <key>NSBonjourServices</key>
  <array>
    <string>_lutron._tcp</string>
  </array>
</dict>
</plist>
EOF

# Ad-hoc sign so macOS grants Local Network permissions cleanly
codesign --force --deep --sign - "$APP"

echo "Built $APP successfully!"
