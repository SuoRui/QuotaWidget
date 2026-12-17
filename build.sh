#!/bin/zsh
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
BUILD_DIR="$PROJECT_DIR/build"
APP_NAME="QuotaWidget"
APP_BUNDLE="$BUILD_DIR/$APP_NAME.app"
CONTENTS_DIR="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"
PLUGINS_DIR="$CONTENTS_DIR/PlugIns"

EXT_NAME="QuotaWidgetExtension"
EXT_BUNDLE="$PLUGINS_DIR/$EXT_NAME.appex"
EXT_CONTENTS="$EXT_BUNDLE/Contents"
EXT_MACOS="$EXT_CONTENTS/MacOS"
EXT_RESOURCES="$EXT_CONTENTS/Resources"

ICON_SRC="$PROJECT_DIR/Resources/AppIcon.icns"

# Regenerate AppIcon.icns if missing
if [[ ! -f "$ICON_SRC" ]]; then
  echo "Generating AppIcon.icns..."
  mkdir -p "$PROJECT_DIR/Resources"
  rm -rf /tmp/QuotaWidget.iconset
  arch -arm64 swift "$PROJECT_DIR/scripts/generate_icon.swift" /tmp/QuotaWidget.iconset
  iconutil -c icns /tmp/QuotaWidget.iconset -o "$ICON_SRC"
fi

rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR" "$EXT_MACOS" "$EXT_RESOURCES"
mkdir -p /tmp/quota-widget-module-cache
export TMPDIR=/tmp
export CLANG_MODULE_CACHE_PATH=/tmp/quota-widget-module-cache

cp "$ICON_SRC" "$RESOURCES_DIR/AppIcon.icns"
cp "$ICON_SRC" "$EXT_RESOURCES/AppIcon.icns"

echo "Compiling $APP_NAME host app (arm64 macOS native)..."
arch -arm64 swiftc \
  -O \
  -target arm64-apple-macosx14.0 \
  -sdk /Library/Developer/CommandLineTools/SDKs/MacOSX.sdk \
  -module-cache-path /tmp/quota-widget-module-cache \
  -framework AppKit \
  -framework SwiftUI \
  -framework Foundation \
  -framework Combine \
  -framework WidgetKit \
  "$PROJECT_DIR/Sources/Models.swift" \
  "$PROJECT_DIR/Sources/BrandMarks.swift" \
  "$PROJECT_DIR/Sources/QuotaFetchers.swift" \
  "$PROJECT_DIR/Sources/QuotaViewModel.swift" \
  "$PROJECT_DIR/Sources/WidgetView.swift" \
  "$PROJECT_DIR/Sources/DashboardWindowView.swift" \
  "$PROJECT_DIR/Sources/AppDelegate.swift" \
  "$PROJECT_DIR/Sources/main.swift" \
  -o "$MACOS_DIR/$APP_NAME"

cat > "$CONTENTS_DIR/Info.plist" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>zh_CN</string>
    <key>CFBundleExecutable</key>
    <string>QuotaWidget</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon.icns</string>
    <key>CFBundleIconName</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.local.quotawidget</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>AI Quotas</string>
    <key>CFBundleDisplayName</key>
    <string>AI Quotas</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleSupportedPlatforms</key>
    <array>
        <string>MacOSX</string>
    </array>
    <key>CFBundleShortVersionString</key>
    <string>1.3.1</string>
    <key>CFBundleVersion</key>
    <string>15</string>
    <key>CFBundleURLTypes</key>
    <array>
        <dict>
            <key>CFBundleURLName</key>
            <string>com.local.quotawidget</string>
            <key>CFBundleURLSchemes</key>
            <array>
                <string>quotawidget</string>
            </array>
        </dict>
    </array>
    <key>DTPlatformName</key>
    <string>macosx</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
EOF

echo "Compiling $EXT_NAME WidgetKit extension (arm64 macOS native)..."
arch -arm64 swiftc \
  -O \
  -parse-as-library \
  -application-extension \
  -Xlinker -application_extension \
  -Xlinker -e -Xlinker _NSExtensionMain \
  -target arm64-apple-macosx14.0 \
  -sdk /Library/Developer/CommandLineTools/SDKs/MacOSX.sdk \
  -module-cache-path /tmp/quota-widget-module-cache \
  -framework WidgetKit \
  -framework SwiftUI \
  -framework AppKit \
  -framework Foundation \
  "$PROJECT_DIR/Sources/Models.swift" \
  "$PROJECT_DIR/Sources/BrandMarks.swift" \
  "$PROJECT_DIR/Sources/WidgetExtension/QuotaWidgetExtension.swift" \
  -o "$EXT_MACOS/$EXT_NAME"

cat > "$EXT_CONTENTS/Info.plist" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>zh_CN</string>
    <key>CFBundleDisplayName</key>
    <string>AI Quotas</string>
    <key>CFBundleExecutable</key>
    <string>QuotaWidgetExtension</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon.icns</string>
    <key>CFBundleIconName</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.local.quotawidget.extension</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>QuotaWidgetExtension</string>
    <key>CFBundlePackageType</key>
    <string>XPC!</string>
    <key>CFBundleSupportedPlatforms</key>
    <array>
        <string>MacOSX</string>
    </array>
    <key>CFBundleShortVersionString</key>
    <string>1.3.1</string>
    <key>CFBundleVersion</key>
    <string>15</string>
    <key>DTPlatformName</key>
    <string>macosx</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>NSExtension</key>
    <dict>
        <key>NSExtensionPointIdentifier</key>
        <string>com.apple.widgetkit-extension</string>
    </dict>
</dict>
</plist>
EOF

echo "Signing WidgetKit extension with sandbox entitlements..."
codesign --force --sign - \
  --entitlements "$PROJECT_DIR/Sources/WidgetExtension/Entitlements.plist" \
  "$EXT_BUNDLE"

echo "Signing host app bundle..."
codesign --force --sign - "$APP_BUNDLE"

echo "Build complete: $APP_BUNDLE"
