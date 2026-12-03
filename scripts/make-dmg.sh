#!/usr/bin/env bash
# 生成 dist/pdf2zh-<version>.dmg
#
#   ./scripts/make-dmg.sh              # 轻量版：只有 App 外壳，目标机需 make install
#   ./scripts/make-dmg.sh --with-env   # 自包含版：App 内嵌离线环境，首次启动自动安装
#
# 自包含版依赖 dist/pdf2zh-env-<arch>-py312.tar.zst（先 make env-export），
# 或用 ENV_PACK=/path/to/env.tar.zst 指定其它环境包。
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WITH_ENV=0
case "${1:-}" in
  --with-env) WITH_ENV=1 ;;
  "") ;;
  *) echo "用法：$0 [--with-env]" >&2; exit 2 ;;
esac

mkdir -p "$ROOT/dist"
DEST="$ROOT/build" WITH_ENV="$WITH_ENV" bash "$ROOT/scripts/build-app.sh"

VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$ROOT/app/Info.plist")"
STAGE="$ROOT/build/dmg"

if [ "$WITH_ENV" = "1" ]; then
  DMG="$ROOT/dist/pdf2zh-$VERSION-full.dmg"
else
  DMG="$ROOT/dist/pdf2zh-$VERSION.dmg"
fi

rm -rf "$STAGE" "$DMG"
mkdir -p "$STAGE"
cp -R "$ROOT/build/pdf2zh.app" "$STAGE/"
ln -s /Applications "$STAGE/Applications"

echo "==> 打包 $DMG"
hdiutil create -volname "pdf2zh" -srcfolder "$STAGE" -ov -format UDZO -quiet "$DMG"
rm -rf "$STAGE"

echo "==> 完成：${DMG}（$(du -h "$DMG" | cut -f1)）"
if [ "$WITH_ENV" = "1" ]; then
  echo "   自包含版：首次双击会提示安装运行环境，解压到 ~/.venvs/pdf2zh 后自动启动。"
  echo "   首次打开仍需放行 Gatekeeper（未公证），见 README「签名与公证」。"
else
  echo "   轻量版：DMG 只含 App 外壳，目标机仍需 make install 准备 Python 环境。"
  echo "   要分发「双击即装」的版本，用 make dmg-full。"
fi
