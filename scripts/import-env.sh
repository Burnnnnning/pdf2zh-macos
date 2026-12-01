#!/usr/bin/env bash
# 恢复 export-env.sh 导出的离线环境包
#
#   ./scripts/import-env.sh dist/pdf2zh-env-arm64-py312.tar.zst
#   PDF2ZH_ENV_DIR=~/.venvs/pdf2zh ./scripts/import-env.sh <file>
#
# 说明：conda 环境里的脚本带绝对路径 shebang，因此恢复路径默认必须是与导出时相同的
# ~/.venvs/pdf2zh，否则 bin/ 下的命令会指向不存在的解释器。
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ENV_DIR="${PDF2ZH_ENV_DIR:-$HOME/.venvs/pdf2zh}"
ARCHIVE="${1:-}"

[ -n "$ARCHIVE" ] || { echo "用法：$0 <env.tar.zst>" >&2; exit 2; }
[ -f "$ARCHIVE" ] || { echo "文件不存在：$ARCHIVE" >&2; exit 1; }
command -v zstd >/dev/null 2>&1 || { echo "需要 zstd：brew install zstd" >&2; exit 1; }

if [ -e "$ENV_DIR" ]; then
  echo "目标已存在：$ENV_DIR"
  printf '删除并覆盖？[y/N] '; read -r ans
  [ "$ans" = "y" ] || [ "$ans" = "Y" ] || { echo "已取消"; exit 0; }
  rm -rf "$ENV_DIR"
fi

mkdir -p "$(dirname "$ENV_DIR")"
echo "==> 解包到 $(dirname "$ENV_DIR")"
zstd -dc "$ARCHIVE" | tar -C "$(dirname "$ENV_DIR")" -xf -

"$ENV_DIR/bin/pdf2zh" --version
echo "==> 恢复完成：$ENV_DIR"
echo "   下一步：make app 安装 App（或直接运行 $ENV_DIR/bin/pdf2zh -i）"
