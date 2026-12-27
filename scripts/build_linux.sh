#!/usr/bin/env bash
# Build the upstream PaintFE engine on Linux (Debian/Ubuntu) and deploy it to
# deploy_linux/engine/PaintFE with a VERSION file.
#
# Usage:
#   bash scripts/build_linux.sh --deps                       # install system build deps only
#   bash scripts/build_linux.sh --from ../PaintFE-src        # build an existing checkout
#   bash scripts/build_linux.sh --clone                      # shallow-clone upstream main then build
#   bash scripts/build_linux.sh --copy-lingofuse <dir>       # copy LingoFuse Linux prebuild libs into deploy_linux/lib
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
UPSTREAM="https://github.com/kylejckson/PaintFE.git"
SRC=""
CLONE=0
DEPS=0
LF_DIR=""

APT_PACKAGES=(
  build-essential pkg-config cmake nasm libclang-dev libssl-dev libfontconfig1-dev
  libgtk-3-dev libxcb-render0-dev libxcb-shape0-dev libxcb-xfixes0-dev libxkbcommon-dev
  libvulkan-dev libwayland-dev libegl1-mesa-dev libheif1 mesa-vulkan-drivers vulkan-tools
  libx11-dev libxrandr-dev libxi-dev libxcursor-dev libxinerama-dev
  libwayland-client0 libwayland-egl1 ca-certificates curl git
)

usage() {
  sed -n '2,12p' "$0"
}

while [ $# -gt 0 ]; do
  case "$1" in
    --deps) DEPS=1; shift ;;
    --clone) CLONE=1; shift ;;
    --from) SRC="${2:?--from needs a directory}"; shift 2 ;;
    --copy-lingofuse) LF_DIR="${2:?--copy-lingofuse needs a directory}"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "unknown argument: $1" >&2; usage; exit 2 ;;
  esac
done

install_deps() {
  echo "== installing system build dependencies (apt)"
  if [ -f /etc/apt/sources.list ] && ! grep -qE '^deb ' /etc/apt/sources.list 2>/dev/null; then
    echo "note: /etc/apt/sources.list has no active deb lines; configure your mirror first" >&2
  fi
  export DEBIAN_FRONTEND=noninteractive
  apt-get update -y
  apt-get install -y --no-install-recommends "${APT_PACKAGES[@]}"
}

ensure_rust() {
  if command -v cargo >/dev/null 2>&1; then
    return
  fi
  if [ -f "$HOME/.cargo/env" ]; then
    # shellcheck disable=SC1090
    source "$HOME/.cargo/env"
  fi
  if command -v cargo >/dev/null 2>&1; then
    return
  fi
  echo "== installing Rust toolchain 1.96.1 (rustup minimal)"
  curl -sSf https://sh.rustup.rs -o /tmp/rustup-init.sh
  CARGO_HOME="$HOME/.cargo" RUSTUP_HOME="$HOME/.rustup" sh /tmp/rustup-init.sh -y \
    --default-toolchain 1.96.1 --profile minimal
  # shellcheck disable=SC1090
  source "$HOME/.cargo/env"
}

if [ "$DEPS" = "1" ]; then
  install_deps
fi

if [ -n "$LF_DIR" ]; then
  mkdir -p "$ROOT/deploy_linux/lib"
  cp -a "$LF_DIR"/. "$ROOT/deploy_linux/lib/"
  if [ -f "$ROOT/deploy_linux/lib/libLingoFuse.so" ] && [ ! -e "$ROOT/deploy_linux/lib/liblingofuse.so" ]; then
    ln -s libLingoFuse.so "$ROOT/deploy_linux/lib/liblingofuse.so"
  fi
  echo "== LingoFuse runtime copied to deploy_linux/lib"
fi

if [ "$CLONE" = "1" ]; then
  TARGET="${SRC:-$ROOT/../PaintFE}"
  if [ ! -d "$TARGET/.git" ]; then
    git clone --depth 1 "$UPSTREAM" "$TARGET"
  fi
  SRC="$TARGET"
fi

if [ -n "$SRC" ]; then
  SRC="$(cd "$SRC" && pwd)"
  ensure_rust
  echo "== cargo build --release in $SRC"
  ( cd "$SRC" && cargo build --release )
  BIN="$SRC/target/release/PaintFE"
  if [ ! -f "$BIN" ]; then
    echo "build output missing: $BIN" >&2
    exit 1
  fi
  VER="$(grep -m1 -E '^version[[:space:]]*=' "$SRC/Cargo.toml" | sed -E 's/.*"([^"]+)".*/\1/' || true)"
  if [ -z "$VER" ]; then
    VER="1.5.11"
  fi
  mkdir -p "$ROOT/deploy_linux/engine"
  cp "$BIN" "$ROOT/deploy_linux/engine/PaintFE"
  chmod +x "$ROOT/deploy_linux/engine/PaintFE"
  printf '%s\n' "$VER" > "$ROOT/deploy_linux/engine/VERSION"
  echo "== engine deployed: $ROOT/deploy_linux/engine/PaintFE (version $VER)"
fi

if [ "$DEPS" = "0" ] && [ -z "$LF_DIR" ] && [ -z "$SRC" ]; then
  usage
  exit 0
fi
echo "done."