#!/usr/bin/env bash
# 构建改版 PaintFE GUI（带“完成并返回”宿主回传能力）。
#
# 用法：
#   bash scripts/build_paintfe_gui_linux.sh                 # 克隆上游固定提交 -> 打补丁 -> 编译
#   bash scripts/build_paintfe_gui_linux.sh --src <dir>     # 使用已有的 PaintFE 源码检出（不存在则克隆）
#   bash scripts/build_paintfe_gui_linux.sh --skip-build    # 仅准备源码并打补丁
#
# 产物：build/paintfe_gui/PaintFE（Linux x86_64 可执行文件）
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
UPSTREAM="https://github.com/kylejckson/PaintFE.git"
UPSTREAM_COMMIT="fcd8fe75f75e9eb69aeee9f97fa3a3710b5315b8"
PATCH="$ROOT/patches/paintfe-gui-host-return.patch"
SRC="$ROOT/../PaintFE-gui-src"
SKIP_BUILD=0

usage() {
  sed -n '2,10p' "$0"
}

while [ $# -gt 0 ]; do
  case "$1" in
    --src) SRC="${2:?--src needs a directory}"; shift 2 ;;
    --skip-build) SKIP_BUILD=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "unknown argument: $1" >&2; usage; exit 2 ;;
  esac
done

if [ ! -f "$PATCH" ]; then
  echo "缺少补丁文件：$PATCH" >&2
  exit 1
fi

# 1) 准备与上游固定提交一致的源码
if [ ! -d "$SRC/.git" ]; then
  echo "== 克隆上游 PaintFE ($UPSTREAM)"
  git clone --filter=blob:none "$UPSTREAM" "$SRC"
fi
(
  cd "$SRC"
  if ! git cat-file -e "${UPSTREAM_COMMIT}^{commit}" 2>/dev/null; then
    git fetch --depth 1 origin "$UPSTREAM_COMMIT"
  fi
  if [ "$(git rev-parse HEAD)" != "$UPSTREAM_COMMIT" ]; then
    git checkout --detach "$UPSTREAM_COMMIT"
  fi
  if git apply --check "$PATCH" 2>/dev/null; then
    git apply "$PATCH"
    echo "== 已应用补丁：$PATCH"
  elif git apply --reverse --check "$PATCH" 2>/dev/null; then
    echo "== 补丁已应用，跳过"
  else
    echo "补丁无法应用，请确认源码是否已修改；可删除源码目录重试" >&2
    exit 1
  fi
)

if [ "$SKIP_BUILD" = "1" ]; then
  echo "== 源码已就绪：$SRC"
  exit 0
fi

# 2) Rust 工具链
if ! command -v cargo >/dev/null 2>&1 && [ -f "$HOME/.cargo/env" ]; then
  # shellcheck disable=SC1090
  source "$HOME/.cargo/env"
fi
if ! command -v cargo >/dev/null 2>&1; then
  echo "未找到 cargo，请先安装 Rust 工具链（https://rustup.rs）" >&2
  exit 1
fi

# 3) 某些精简系统只装了 libgtk-3.so.0 而无 -dev 符号链接；自动准备链接目录
DEV_LIB="$ROOT/build/paintfe-devlib"
mkdir -p "$DEV_LIB"
for lib in libgtk-3 libgdk-3 libatk-1.0; do
  if [ ! -e "$DEV_LIB/$lib.so" ]; then
    for dir in /usr/lib/x86_64-linux-gnu /lib/x86_64-linux-gnu /usr/lib64 /usr/lib; do
      if [ -e "$dir/$lib.so.0" ]; then
        ln -sf "$dir/$lib.so.0" "$DEV_LIB/$lib.so"
        break
      fi
    done
  fi
done
export LIBRARY_PATH="$DEV_LIB${LIBRARY_PATH:+:$LIBRARY_PATH}"

# 4) 编译
echo "== cargo build --release"
(
  cd "$SRC"
  cargo build --release
)
BIN="$SRC/target/release/PaintFE"
if [ ! -f "$BIN" ]; then
  echo "编译产物缺失：$BIN" >&2
  exit 1
fi
mkdir -p "$ROOT/build/paintfe_gui"
cp "$BIN" "$ROOT/build/paintfe_gui/PaintFE"
chmod +x "$ROOT/build/paintfe_gui/PaintFE"
printf '%s\n' "$UPSTREAM_COMMIT" > "$ROOT/build/paintfe_gui/VERSION"
echo "== 改版 PaintFE 已构建：$ROOT/build/paintfe_gui/PaintFE"
sha256sum "$ROOT/build/paintfe_gui/PaintFE" || true