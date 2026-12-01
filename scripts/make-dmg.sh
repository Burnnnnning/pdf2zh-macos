#!/usr/bin/env bash
# 生成 dist/pdf2zh-<version>.dmg（内含 App + Applications 快捷方式）
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DEST="$ROOT/build" bash "$ROOT/scripts/build-app.sh"

VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$ROOT/app/Info.plist")"
STAGE="$ROOT/build/dmg"
DMG="$ROOT/dist/pdf2zh-$VERSION.dmg"

rm -rf "$STAGE" "$DMG"
mkdir -p "$STAGE" "$ROOT/dist"
cp -R "$ROOT/build/pdf2zh.app" "$STAGE/"
ln -s /Applications "$STAGE/Applications"

echo "==> 打包 $DMG"
hdiutil create -volname "pdf2zh" -srcfolder "$STAGE" -ov -format UDZO -quiet "$DMG"
rm -rf "$STAGE"

echo "==> 完成：$DMG"
echo "   提示：DMG 只含 App 外壳，目标机仍需 make install 准备 Python 环境。"
