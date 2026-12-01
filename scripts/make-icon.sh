#!/usr/bin/env bash
# 从 app/icons/icon_source.webp 重新生成 icon_1024.png 与 AppIcon.icns
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PY="${PDF2ZH_ENV_DIR:-$HOME/.venvs/pdf2zh}/bin/python"
[ -x "$PY" ] || PY="$(command -v python3)"
CONTENT="${CONTENT:-960}"

"$PY" "$ROOT/app/icons/make_icon.py" --content "$CONTENT"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/AppIcon.iconset"
SRC="$ROOT/app/icons/icon_1024.png"
for s in 16 32 128 256 512; do
  sips -z "$s" "$s" "$SRC" --out "$TMP/AppIcon.iconset/icon_${s}x${s}.png" >/dev/null
  sips -z $((s * 2)) $((s * 2)) "$SRC" --out "$TMP/AppIcon.iconset/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$TMP/AppIcon.iconset" -o "$ROOT/app/AppIcon.icns"
echo "==> 已生成 app/AppIcon.icns（content=${CONTENT}px）"
