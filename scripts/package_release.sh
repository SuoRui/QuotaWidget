#!/bin/zsh
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
DIST_DIR="$PROJECT_DIR/dist"
APP_BUNDLE="$PROJECT_DIR/build/QuotaWidget.app"

# Read version directly from build.sh / Info.plist after building
"$PROJECT_DIR/build.sh"

VERSION="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$APP_BUNDLE/Contents/Info.plist")"
ARCH="arm64"
ZIP_NAME="QuotaWidget-v${VERSION}-${ARCH}.zip"
DMG_NAME="QuotaWidget-v${VERSION}-${ARCH}.dmg"
STAGE_DIR="/tmp/QuotaWidget-dmg-stage"

rm -rf "$DIST_DIR" "$STAGE_DIR"
mkdir -p "$DIST_DIR" "$STAGE_DIR"

echo "Creating ZIP archive: $DIST_DIR/$ZIP_NAME"
ditto -c -k --sequesterRsrc --keepParent "$APP_BUNDLE" "$DIST_DIR/$ZIP_NAME"

echo "Staging DMG contents..."
cp -R "$APP_BUNDLE" "$STAGE_DIR/QuotaWidget.app"
ln -s /Applications "$STAGE_DIR/Applications"

cat > "$STAGE_DIR/安装说明.txt" << 'EOF'
QuotaWidget (AI Quotas) 安装说明
================================

1. 将 QuotaWidget.app 拖入右侧 Applications（应用程序）文件夹。
2. 由于本软件采用本地 Ad-hoc 签名（未经过 Apple 付费公证），首次打开前请在「终端」执行：

   xattr -dr com.apple.quarantine /Applications/QuotaWidget.app
   open /Applications/QuotaWidget.app

3. 添加 macOS 原生桌面小组件：
   在桌面空白处右键 -> 编辑小组件 -> 搜索 "AI Quotas" 拖到桌面即可。
   （若未立即显示，可在终端执行：pluginkit -a /Applications/QuotaWidget.app/Contents/PlugIns/QuotaWidgetExtension.appex）

4. 建议在应用管理界面的「同步与偏好」中开启「开机自动后台同步」，确保桌面小组件持续自动更新。
EOF

echo "Creating DMG image: $DIST_DIR/$DMG_NAME"
hdiutil create \
  -volname "AI Quotas v${VERSION}" \
  -srcfolder "$STAGE_DIR" \
  -ov \
  -format UDZO \
  "$DIST_DIR/$DMG_NAME"

rm -rf "$STAGE_DIR"

echo "Computing SHA-256 checksums..."
(cd "$DIST_DIR" && shasum -a 256 "$DMG_NAME" "$ZIP_NAME" > SHA256SUMS.txt)

echo "Release artifacts ready in $DIST_DIR:"
ls -lh "$DIST_DIR"
cat "$DIST_DIR/SHA256SUMS.txt"
