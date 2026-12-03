#!/usr/bin/env bash
# 编译 pdf2zh.app（Swift 启动器）、ad-hoc 签名并安装到 ${DEST}（默认 /Applications）
#
#   ./scripts/build-app.sh
#   DEST=~/Applications ./scripts/build-app.sh
#   UNIVERSAL=1 ./scripts/build-app.sh   # 同时编译 arm64 + x86_64 并 lipo
#   WITH_ENV=1 ./scripts/build-app.sh    # 把 dist/pdf2zh-env-<arch>-py312.tar.gz 嵌进 App
#   ENV_PACK=/path/to/env.tar.gz WITH_ENV=1 ./scripts/build-app.sh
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
cp "$ROOT/app/launch_gui.py"    "$APP/Contents/Resources/launch_gui.py"
cp "$ROOT/scripts/import-env.sh" "$APP/Contents/Resources/import-env.sh"

if [ "${WITH_ENV:-0}" = "1" ]; then
  /usr/libexec/PlistBuddy -c "Set :LSMinimumSystemVersion ${RUNTIME_MIN_MACOS:-15.0}" "$APP/Contents/Info.plist"
fi
MIN_MACOS="$(/usr/libexec/PlistBuddy -c 'Print :LSMinimumSystemVersion' "$APP/Contents/Info.plist")"
HOST_ARCH="$(uname -m)"

if [ "${UNIVERSAL:-0}" = "1" ]; then
  echo "==> 编译 arm64 + x86_64（universal）"
  swiftc -O -target "arm64-apple-macos$MIN_MACOS"  -framework Cocoa "$ROOT/app/main.swift" -o "$BUILD/pdf2zh-arm64"
  swiftc -O -target "x86_64-apple-macos$MIN_MACOS" -framework Cocoa "$ROOT/app/main.swift" -o "$BUILD/pdf2zh-x86_64"
  lipo -create -output "$APP/Contents/MacOS/pdf2zh" "$BUILD/pdf2zh-arm64" "$BUILD/pdf2zh-x86_64"
else
  echo "==> 编译本机架构"
  swiftc -O -target "$HOST_ARCH-apple-macos$MIN_MACOS" -framework Cocoa "$ROOT/app/main.swift" -o "$APP/Contents/MacOS/pdf2zh"
fi

# 可选：把离线环境包塞进 App，做成「双击即装」的自包含版本（make dmg-full）
if [ "${WITH_ENV:-0}" = "1" ]; then
  ENV_PACK="${ENV_PACK:-$ROOT/dist/pdf2zh-env-$HOST_ARCH-py312.tar.gz}"
  [ -f "$ENV_PACK" ] || {
    echo "缺少环境包：$ENV_PACK" >&2
    echo "先执行 make env-export，或指定 ENV_PACK=/path/to/pdf2zh-env-*.tar.gz" >&2
    exit 1
  }
  if [ -f "$ENV_PACK.sha256" ]; then
    expected="$(cut -d' ' -f1 "$ENV_PACK.sha256")"
    actual="$(shasum -a 256 "$ENV_PACK" | cut -d' ' -f1)"
    if [ "$expected" != "$actual" ]; then
      echo "环境包校验失败：$ENV_PACK" >&2
      exit 1
    fi
    echo "==> 环境包 sha256 校验通过"
  fi
  case "$ENV_PACK" in
    *.tar.gz|*.tgz) suffix=tar.gz ;;
    *.tar.zst) suffix=tar.zst ;;
    *) echo "环境包必须是 .tar.gz、.tgz 或 .tar.zst：$ENV_PACK" >&2; exit 1 ;;
  esac
  cp "$ENV_PACK" "$APP/Contents/Resources/pdf2zh-env.$suffix"
  echo "==> 已嵌入环境包：$(basename "$ENV_PACK")（$(du -h "$ENV_PACK" | cut -f1)）"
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
