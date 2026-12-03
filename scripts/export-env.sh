#!/usr/bin/env bash
# 导出可离线复用的 Python 环境包（默认 dist/pdf2zh-env-<arch>-py312.tar.gz）
#
#   ./scripts/export-env.sh          # gzip，约 310 MB；macOS 自带 tar 就能解，无外部依赖
#   ./scripts/export-env.sh --zstd   # zstd，约 265 MB；需要 zstd（brew install zstd）
#
# 注意：这类包体积很大，**不要提交到 GitHub**（单文件上限 100 MB），
# 只适合本机备份、内网分发，或作为 make dmg-full 的内嵌运行时。
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ENV_DIR="${PDF2ZH_ENV_DIR:-$HOME/.venvs/pdf2zh}"
OUT_DIR="$ROOT/dist"

FORMAT="gz"
case "${1:-}" in
  "") ;;
  --zstd) FORMAT="zst" ;;
  *) echo "用法：$0 [--zstd]" >&2; exit 2 ;;
esac

[ -x "$ENV_DIR/bin/python" ] || { echo "环境不存在：$ENV_DIR" >&2; exit 1; }
[ -x "$ENV_DIR/bin/pdf2zh" ] || { echo "环境内未安装 pdf2zh：$ENV_DIR" >&2; exit 1; }
if [ -f "$ENV_DIR/pyvenv.cfg" ] || [ ! -d "$ENV_DIR/conda-meta" ]; then
  echo "只能导出自带 Python 的 conda 环境；Homebrew venv 不能作为离线包迁移。" >&2
  echo "请用 conda 在新目录安装 Python 3.12 和 pdf2zh，再用 PDF2ZH_ENV_DIR 指向该目录导出。" >&2
  exit 1
fi
ARCH="$("$ENV_DIR/bin/python" -IB -c '
from pathlib import Path
import platform
import sys

root = Path(sys.argv[1]).resolve()
if sys.version_info[:2] != (3, 12) or not Path(sys.executable).resolve().is_relative_to(root):
    sys.exit("离线环境必须自带 Python 3.12 解释器。")
print(platform.machine())
' "$ENV_DIR")"

mkdir -p "$OUT_DIR"

if [ "$FORMAT" = "zst" ]; then
  command -v zstd >/dev/null 2>&1 || { echo "需要 zstd：brew install zstd" >&2; exit 1; }
  OUT="$OUT_DIR/pdf2zh-env-${ARCH}-py312.tar.zst"
  echo "==> 压缩 ${ENV_DIR}（$(du -sh "$ENV_DIR" | cut -f1)），输出 $OUT"
  tar -C "$(dirname "$ENV_DIR")" \
      --exclude='__pycache__' \
      --exclude='*.pyc' \
      -cf - "$(basename "$ENV_DIR")" | zstd -3 -T0 -q -o "$OUT"
else
  OUT="$OUT_DIR/pdf2zh-env-${ARCH}-py312.tar.gz"
  echo "==> 压缩 ${ENV_DIR}（$(du -sh "$ENV_DIR" | cut -f1)），输出 $OUT"
  tar -C "$(dirname "$ENV_DIR")" \
      --exclude='__pycache__' \
      --exclude='*.pyc' \
      -czf "$OUT" "$(basename "$ENV_DIR")"
fi

shasum -a 256 "$OUT" > "$OUT.sha256"
echo "==> 完成：${OUT}（$(du -h "$OUT" | cut -f1)）"
echo "   校验：$(cat "$OUT.sha256")"
