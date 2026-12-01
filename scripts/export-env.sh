#!/usr/bin/env bash
# 导出可离线复用的 Python 环境包（默认 dist/pdf2zh-env-<arch>-py312.tar.zst）
#
# 注意：这类包体积约 300–400 MB，**不要提交到 GitHub**（单文件上限 100 MB）。
# 它只适合本机备份或内网分发。
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ENV_DIR="${PDF2ZH_ENV_DIR:-$HOME/.venvs/pdf2zh}"
ARCH="$(uname -m)"
OUT_DIR="$ROOT/dist"
OUT="$OUT_DIR/pdf2zh-env-${ARCH}-py312.tar.zst"

[ -x "$ENV_DIR/bin/python" ] || { echo "环境不存在：$ENV_DIR" >&2; exit 1; }
command -v zstd >/dev/null 2>&1 || { echo "需要 zstd：brew install zstd" >&2; exit 1; }

mkdir -p "$OUT_DIR"
echo "==> 压缩 ${ENV_DIR}（$(du -sh "$ENV_DIR" | cut -f1)），输出 $OUT"

tar -C "$(dirname "$ENV_DIR")" \
    --exclude='__pycache__' \
    --exclude='*.pyc' \
    -cf - "$(basename "$ENV_DIR")" | zstd -3 -T0 -q -o "$OUT"

shasum -a 256 "$OUT" > "$OUT.sha256"
echo "==> 完成：${OUT}（$(du -h "$OUT" | cut -f1)）"
echo "   校验：$(cat "$OUT.sha256")"
