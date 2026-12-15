#!/bin/zsh
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_SRC="$PROJECT_DIR/build/QuotaWidget.app"
DEST_DIR="$HOME/Applications"
APP_DST="$DEST_DIR/QuotaWidget.app"
EXT_DST="$APP_DST/Contents/PlugIns/QuotaWidgetExtension.appex"
LAUNCH_AGENT="$HOME/Library/LaunchAgents/com.local.quotawidget.plist"

if [[ ! -d "$APP_SRC" ]]; then
  "$PROJECT_DIR/build.sh"
fi

mkdir -p "$DEST_DIR"

# Quit running instances if present
pkill -x QuotaWidget 2>/dev/null || true
pkill -x QuotaWidgetExtension 2>/dev/null || true
sleep 0.4

rm -rf "$APP_DST"
cp -R "$APP_SRC" "$APP_DST"
touch "$APP_DST"

# Update LaunchAgent with --background flag if launch-at-login is enabled
if [[ -f "$LAUNCH_AGENT" ]]; then
cat > "$LAUNCH_AGENT" << EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>com.local.quotawidget</string>
    <key>ProgramArguments</key>
    <array>
        <string>$APP_DST/Contents/MacOS/QuotaWidget</string>
        <string>--background</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
    <key>KeepAlive</key>
    <false/>
</dict>
</plist>
EOF
fi

# Register app & WidgetKit extension with macOS LaunchServices / PlugInKit
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$APP_DST"
if [[ -d "$EXT_DST" ]]; then
  pluginkit -a "$EXT_DST" || true
  pluginkit -e use -i com.local.quotawidget.extension || true
fi

echo "Installed to: $APP_DST"
open "$APP_DST"
echo "QuotaWidget launched."
