#!/usr/bin/env bash
# 卸载 pdf2zh-macos
#
#   ./scripts/uninstall.sh           # 移除 App、CLI 软链
#   ./scripts/uninstall.sh --purge   # 额外删除 ~/.venvs/pdf2zh 与模型/字体/缓存
set -euo pipefail

ENV_DIR="${PDF2ZH_ENV_DIR:-$HOME/.venvs/pdf2zh}"
PURGE=0
[ "${1:-}" = "--purge" ] && PURGE=1

log() { printf '\033[1;34m==>\033[0m %s\n' "$*"; }

osascript -e 'quit app "pdf2zh"' >/dev/null 2>&1 || true
sleep 1

for app in /Applications/pdf2zh.app "$HOME/Applications/pdf2zh.app"; do
  [ -d "$app" ] && { rm -rf "$app"; log "已删除 $app"; }
done

BREW_BIN="$(brew --prefix 2>/dev/null || echo /usr/local)/bin/pdf2zh"
[ -L "$BREW_BIN" ] && { rm -f "$BREW_BIN"; log "已删除软链 $BREW_BIN"; }

if [ "$PURGE" = "1" ]; then
  rm -rf "$ENV_DIR"                     && log "已删除环境 $ENV_DIR"
  rm -rf "$HOME/.cache/babeldoc"        && log "已删除模型/字体缓存 ~/.cache/babeldoc"
  rm -rf "$HOME/.config/PDFMathTranslate" && log "已删除配置 ~/.config/PDFMathTranslate"
  rm -rf "$HOME/Library/Logs/pdf2zh"    && log "已删除日志"
else
  log "保留环境与缓存；彻底清理请加 --purge"
fi
