#!/usr/bin/env bash
# pdf2zh-macos · 安装 Python 引擎 + 编译安装 App
#
#   ./scripts/install.sh                 # 全量安装（环境 + App）
#   PDF2ZH_SKIP_APP=1 ./scripts/install.sh   # 只装环境
#   PDF2ZH_ENV_DIR=/opt/pdf2zh ./scripts/install.sh   # 换环境路径（App 仍假设默认路径）
#   ./scripts/install.sh --lock          # 按 requirements.lock.txt 精确复现
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ENV_DIR="${PDF2ZH_ENV_DIR:-$HOME/.venvs/pdf2zh}"
PY_VER="3.12"
USE_LOCK=0

for arg in "$@"; do
  case "$arg" in
    --lock) USE_LOCK=1 ;;
    -h|--help) sed -n '2,9p' "$0"; exit 0 ;;
    *) echo "未知参数：$arg" >&2; exit 2 ;;
  esac
done

log()  { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m!!\033[0m  %s\n' "$*"; }
die()  { printf '\033[1;31mxx\033[0m  %s\n' "$*" >&2; exit 1; }

PIP_EXTRA=()
[ -n "${PIP_INDEX_URL:-}" ] && PIP_EXTRA=(-i "$PIP_INDEX_URL")

# ---------- 1. Python 3.12 环境 ----------
if [ -x "$ENV_DIR/bin/python" ] && "$ENV_DIR/bin/python" -c 'import sys; sys.exit(0 if sys.version_info[:2]==(3,12) else 1)' 2>/dev/null; then
  log "复用已有 Python 3.12 环境：$ENV_DIR"
else
  find_conda() {
    command -v conda 2>/dev/null && return 0
    for p in /opt/homebrew/Caskroom/miniconda/base/bin/conda \
             /opt/homebrew/anaconda3/bin/conda \
             "$HOME/miniconda3/bin/conda" "$HOME/anaconda3/bin/conda" \
             /opt/miniconda3/bin/conda; do
      [ -x "$p" ] && { echo "$p"; return 0; }
    done
    return 1
  }

  # 默认走社区频道 conda-forge：Anaconda 官方频道在新版 conda 下要求先接受服务条款，
  # 非交互环境会直接失败。需要官方频道时用 CONDA_CHANNEL_ARGS 覆盖。
  CHANNEL_ARGS="${CONDA_CHANNEL_ARGS:--c conda-forge --override-channels}"

  conda_install() {
    local clog
    clog="$(mktemp -t pdf2zh-conda)"
    # shellcheck disable=SC2086
    if "$CONDA_BIN" create -y -p "$ENV_DIR" "python=$PY_VER" $CHANNEL_ARGS >"$clog" 2>&1; then
      rm -f "$clog"
      return 0
    fi
    if grep -qi "Terms of Service" "$clog"; then
      warn "conda 官方频道需要先接受 Anaconda 服务条款，非交互环境无法自动处理。"
      warn "  方案 A：conda tos accept --override-channels --channel https://repo.anaconda.com/pkgs/main --channel https://repo.anaconda.com/pkgs/r"
      warn "  方案 B：显式指定社区频道：CONDA_CHANNEL_ARGS='-c conda-forge --override-channels' make install"
    fi
    warn "conda 创建环境失败，最近 15 行日志："
    tail -15 "$clog" | sed 's/^/    /' >&2
    rm -f "$clog"
    return 1
  }

  brew_install() {
    command -v brew >/dev/null 2>&1 || return 1
    log "用 Homebrew 的 Python $PY_VER 创建 venv → $ENV_DIR"
    BREW_PY="$(brew --prefix "python@$PY_VER" 2>/dev/null || true)/bin/python$PY_VER"
    if [ ! -x "$BREW_PY" ]; then
      brew install "python@$PY_VER" || return 1
      BREW_PY="$(brew --prefix "python@$PY_VER")/bin/python$PY_VER"
    fi
    "$BREW_PY" -m venv "$ENV_DIR"
  }

  MAKE_ENV_OK=0
  if CONDA_BIN="$(find_conda)"; then
    log "用 conda 创建 Python $PY_VER 环境 → $ENV_DIR"
    if conda_install; then
      MAKE_ENV_OK=1
    else
      warn "conda 失败，尝试回退到 Homebrew Python"
      rm -rf "$ENV_DIR"
    fi
  fi

  if [ "$MAKE_ENV_OK" != "1" ]; then
    if brew_install; then
      MAKE_ENV_OK=1
    fi
  fi

  [ "$MAKE_ENV_OK" = "1" ] || die "无法创建 Python $PY_VER 环境。请先执行 brew install python@3.12，或用 CONDA_CHANNEL_ARGS 指定可用的 conda 频道。"
fi

PY="$ENV_DIR/bin/python"
"$PY" -c 'import sys; assert sys.version_info[:2]==(3,12), sys.version' \
  || die "$ENV_DIR 里的 Python 不是 3.12"

# ---------- 2. 依赖 ----------
REQ="$ROOT/engine/requirements.txt"
[ "$USE_LOCK" = "1" ] && REQ="$ROOT/engine/requirements.lock.txt"

log "升级 pip"
"$PY" -m pip install --upgrade pip -q ${PIP_EXTRA[@]+"${PIP_EXTRA[@]}"}

log "安装依赖：$(basename "$REQ")（首次约 700 MB）"
"$PY" -m pip install ${PIP_EXTRA[@]+"${PIP_EXTRA[@]}"} -r "$REQ"

log "校验 import 与版本"
"$ENV_DIR/bin/pdf2zh" --version

# ---------- 3. CLI 软链 ----------
BREW_PREFIX_BIN="$(brew --prefix 2>/dev/null || echo /usr/local)/bin"
if [ -d "$BREW_PREFIX_BIN" ] && [ -w "$BREW_PREFIX_BIN" ]; then
  ln -sf "$ENV_DIR/bin/pdf2zh" "$BREW_PREFIX_BIN/pdf2zh"
  log "已建立 CLI 软链：$BREW_PREFIX_BIN/pdf2zh"
else
  warn "未写入 ${BREW_PREFIX_BIN}，需要时手动：export PATH=\"$ENV_DIR/bin:\$PATH\""
fi

# ---------- 4. App ----------
if [ "${PDF2ZH_SKIP_APP:-0}" != "1" ]; then
  bash "$ROOT/scripts/build-app.sh"
else
  log "跳过 App 构建（PDF2ZH_SKIP_APP=1）"
fi

cat <<EOF

安装完成 ✔
  环境：$ENV_DIR
  启动：/Applications/pdf2zh.app   （或 make app 重新安装）
  日志：~/Library/Logs/pdf2zh/pdf2zh.log
  首次翻译会自动下载 ONNX 版面模型与中文字体（约 85 MB）到 ~/.cache/babeldoc
EOF
