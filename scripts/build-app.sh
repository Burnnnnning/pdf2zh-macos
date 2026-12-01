#!/usr/bin/env bash
# 编译 pdf2zh.app（Swift 启动器）、ad-hoc 签名并安装到 ${DEST}（默认 /Applications）
#
#   ./scripts/build-app.sh
#   DEST=~/Applications ./scripts/build-app.sh
#   UNIVERSAL=1 ./scripts/build-app.sh   # 同时编译 arm64 + x86_64 并 lipo
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DEST="${DEST:-/Applications}"
BUILD="$ROOT/build"
APP="$BUILD/pdf2zh.app"

command -v swiftc >/dev/null 2>&1 || {
  echo "缺少 swiftc，请先安装 Xcode Command Line Tools：xcode-select --install" >&2
  exit 1
}

rm -rf "$BUILD"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$ROOT/app/Info.plist"       "$APP/Contents/Info.plist"
cp "$ROOT/app/AppIcon.icns"     "$APP/Contents/Resources/AppIcon.icns"

if [ "${UNIVERSAL:-0}" = "1" ]; then
  echo "==> 编译 arm64 + x86_64（universal）"
  swiftc -O -target arm64-apple-macos12  -framework Cocoa "$ROOT/app/main.swift" -o "$BUILD/pdf2zh-arm64"
  swiftc -O -target x86_64-apple-macos12 -framework Cocoa "$ROOT/app/main.swift" -o "$BUILD/pdf2zh-x86_64"
  lipo -create -output "$APP/Contents/MacOS/pdf2zh" "$BUILD/pdf2zh-arm64" "$BUILD/pdf2zh-x86_64"
else
  echo "==> 编译本机架构"
  swiftc -O -framework Cocoa "$ROOT/app/main.swift" -o "$APP/Contents/MacOS/pdf2zh"
fi

codesign --force --deep -s - "$APP" >/dev/null
echo "==> 已签名（ad-hoc）"

# 只编译不安装（make-dmg.sh 用 DEST=$ROOT/build 触发）
mkdir -p "$DEST"
if [ "$(cd "$DEST" && pwd -P)" = "$(cd "$BUILD" && pwd -P)" ]; then
  echo "==> 仅在 build/ 编译，不安装"
  exit 0
fi

# 先退出旧实例，避免覆盖正在运行的 App
osascript -e 'quit app "pdf2zh"' >/dev/null 2>&1 || true
sleep 1
rm -rf "$DEST/pdf2zh.app"
cp -R "$APP" "$DEST/"
echo "==> 已安装：$DEST/pdf2zh.app"
