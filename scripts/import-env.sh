#!/usr/bin/env bash
# 恢复 export-env.sh 导出的离线环境包
#
#   ./scripts/import-env.sh dist/pdf2zh-env-arm64-py312.tar.gz
#   PDF2ZH_ENV_DIR=~/.venvs/pdf2zh ./scripts/import-env.sh <file>
#
# 说明：conda 环境里的 bin/* 脚本 shebang 写死了导出时的绝对路径。换用户名/换机器后
# 这里会自动改写成本机路径，所以不必和导出机同一个 home 目录。
set -euo pipefail

ENV_DIR="${PDF2ZH_ENV_DIR:-$HOME/.venvs/pdf2zh}"
ARCHIVE="${1:-}"
REPLACE="${2:-}"

[ -n "$ARCHIVE" ] && { [ -z "$REPLACE" ] || [ "$REPLACE" = "--replace" ]; } || {
  echo "用法：$0 <env.tar.gz|env.tar.zst> [--replace]" >&2; exit 2;
}
[ -f "$ARCHIVE" ] || { echo "文件不存在：$ARCHIVE" >&2; exit 1; }
case "$(basename "$ENV_DIR")" in
  /|.|..) echo "无效的环境目录：$ENV_DIR" >&2; exit 2 ;;
esac
PARENT="$(dirname "$ENV_DIR")"
mkdir -p "$PARENT"
PARENT="$(cd "$PARENT" && pwd -P)"
ENV_DIR="$PARENT/$(basename "$ENV_DIR")"

if { [ -e "$ENV_DIR" ] || [ -L "$ENV_DIR" ]; } && [ "$REPLACE" != "--replace" ]; then
  echo "目标已存在：$ENV_DIR"
  printf '删除并覆盖？[y/N] '; read -r ans
  [ "$ans" = "y" ] || [ "$ans" = "Y" ] || { echo "已取消"; exit 0; }
  REPLACE="--replace"
fi

TMP="$(mktemp -d "$PARENT/.pdf2zh-import.XXXXXX")"
EXTRACT_DIR="$TMP/extracted"
STAGED="$TMP/staged"
BACKUP="$TMP/previous"
INSTALLING=0
VERIFIED=0

cleanup() {
  local status=$?
  if [ "$VERIFIED" != 1 ]; then
    if [ "$INSTALLING" = 1 ] && [ ! -e "$STAGED" ] && [ -e "$ENV_DIR" ]; then
      if ! mv "$ENV_DIR" "$TMP/failed"; then
        echo "未能移走失败的环境；暂存目录保留在 $TMP" >&2
        return 1
      fi
    fi
    if [ -e "$BACKUP" ] || [ -L "$BACKUP" ]; then
      if [ -e "$ENV_DIR" ] || [ -L "$ENV_DIR" ] || ! mv "$BACKUP" "$ENV_DIR"; then
        echo "未能自动恢复旧环境，备份保留在 $BACKUP" >&2
        return 1
      fi
    fi
  fi
  rm -rf "$TMP"
  return "$status"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

extract() {
  case "$ARCHIVE" in
    *.tar.gz|*.tgz)
      tar -C "$EXTRACT_DIR" -xzf "$ARCHIVE" ;;
    *.tar.zst)
      if command -v zstd >/dev/null 2>&1; then
        zstd -dc "$ARCHIVE" | tar -C "$EXTRACT_DIR" -xf -
      elif ! tar -C "$EXTRACT_DIR" -xf "$ARCHIVE"; then
        echo "如果系统 tar 不支持 zstd，请安装 zstd 或使用 .tar.gz 环境包。" >&2
        return 1
      fi ;;
    *)
      tar -C "$EXTRACT_DIR" -xf "$ARCHIVE" ;;
  esac
}

mkdir "$EXTRACT_DIR"
echo "==> 解包 $(basename "$ARCHIVE") → $PARENT"
extract

# 归档顶层目录名与目标不一致时重命名
shopt -s dotglob nullglob
entries=("$EXTRACT_DIR"/*)
shopt -u dotglob nullglob
if [ "${#entries[@]}" = 1 ] && [ -d "${entries[0]}" ] && [ ! -L "${entries[0]}" ]; then
  mv "${entries[0]}" "$STAGED"
else
  mv "$EXTRACT_DIR" "$STAGED"
fi

[ -x "$STAGED/bin/python" ] && [ -x "$STAGED/bin/pdf2zh" ] || {
  echo "环境包缺少可运行的 Python 或 pdf2zh。" >&2; exit 1;
}

# 把导出机的绝对路径改写成本机路径
OLD_PREFIX="$(head -n 1 "$STAGED/bin/pdf2zh" | sed -n 's|^#!\(.*\)/bin/python.*|\1|p')"
if [ -n "$OLD_PREFIX" ] && [ "$OLD_PREFIX" != "$ENV_DIR" ]; then
  echo "==> 路径迁移：$OLD_PREFIX → $ENV_DIR"
  while IFS= read -r f; do
    OLD="$OLD_PREFIX" NEW="$ENV_DIR" perl -pi -e 's/\Q$ENV{OLD}\E/$ENV{NEW}/g' "$f"
  done < <(
    find "$STAGED/bin" "$STAGED/conda-meta" "$STAGED/lib/pkgconfig" -type f \
      -exec grep -IlF -e "$OLD_PREFIX" {} + 2>/dev/null || true
    find "$STAGED/lib" -type f \( -name '*.pth' -o -name '*.egg-link' \) \
      -exec grep -IlF -e "$OLD_PREFIX" {} + 2>/dev/null || true
  )
fi

if [ -e "$ENV_DIR" ] || [ -L "$ENV_DIR" ]; then
  [ "$REPLACE" = "--replace" ] || { echo "导入时目标目录已被创建：$ENV_DIR" >&2; exit 1; }
  mv "$ENV_DIR" "$BACKUP"
fi
INSTALLING=1
mv "$STAGED" "$ENV_DIR"
echo "==> 校验版本（首次导入要编译字节码，约 1 分钟）"
"$ENV_DIR/bin/pdf2zh" --version
VERIFIED=1
echo "==> 恢复完成：$ENV_DIR"
echo "   下一步：make app 安装 App（或直接运行 $ENV_DIR/bin/pdf2zh -i）"
