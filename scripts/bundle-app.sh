#!/bin/bash
set -e

APP_NAME="EnvVault"
BUILD_DIR=".build/release"
APP_BUNDLE="$APP_NAME.app"

echo "Building EnvVaultApp in release mode..."
swift build -c release --product EnvVaultApp

echo "Creating app bundle..."
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS"
mkdir -p "$APP_BUNDLE/Contents/Resources"

cp "$BUILD_DIR/EnvVaultApp" "$APP_BUNDLE/Contents/MacOS/$APP_NAME"

cat > "$APP_BUNDLE/Contents/Info.plist" << 'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>
    <string>EnvVault</string>
    <key>CFBundleDisplayName</key>
    <string>EnvVault</string>
    <key>CFBundleIdentifier</key>
    <string>com.envvault.app</string>
    <key>CFBundleVersion</key>
    <string>1.0.0</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0</string>
    <key>CFBundleExecutable</key>
    <string>EnvVault</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>NSFaceIDUsageDescription</key>
    <string>EnvVault uses biometric authentication to protect your environment variables.</string>
</dict>
</plist>
PLIST

echo "Done! App bundle created at $APP_BUNDLE"
echo "To install: cp -r $APP_BUNDLE /Applications/"
