#!/usr/bin/env bash
# Compile and link the headless Linux Pascal smoke client (FPC 3.2.2).
#
# It needs the Z 系 core units (Z.Core, Z.Json, Z.ShellRunner, ...). Point
# ZCORE_DIR at a directory containing them; ZNET_SRC is only required when
# Z.ShellRunner.pas is not inside ZCORE_DIR.
#
#   ZCORE_DIR=../zcore ZNET_SRC=../zNetV2/source bash scripts/build_pascal_linux.sh
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FPC_BIN="${FPC_BIN:-fpc}"
OUT_DIR="$ROOT/build/linux"
UNIT_DIR="$OUT_DIR/units"
LIB_DIR="$ROOT/deploy_linux/lib"

pick_dir() {
  for d in "$@"; do
    if [ -n "$d" ] && [ -d "$d" ]; then
      printf '%s\n' "$d"
      return 0
    fi
  done
  return 1
}

ZCORE_DIR="${ZCORE_DIR:-}"
if [ -z "$ZCORE_DIR" ]; then
  ZCORE_DIR="$(pick_dir "$ROOT/../zcore" "$ROOT/demos/zcore" "$HOME/zcore" || true)"
fi
if [ -z "$ZCORE_DIR" ] || [ ! -f "$ZCORE_DIR/Z.Core.pas" ] && [ ! -f "$ZCORE_DIR/Z.Core.ppu" ]; then
  echo "Z.Core unit not found. Set ZCORE_DIR to the zcore source/unit directory." >&2
  exit 2
fi

ZNET_SRC="${ZNET_SRC:-}"
if [ ! -f "$ZCORE_DIR/Z.ShellRunner.pas" ] && [ ! -f "$ZCORE_DIR/Z.ShellRunner.ppu" ]; then
  if [ -z "$ZNET_SRC" ]; then
    ZNET_SRC="$(pick_dir "$ROOT/../zNetV2/source" "$ROOT/../LingoFuse/pascal/zNetV2/source" "$HOME/zNetV2/source" || true)"
  fi
  if [ -z "$ZNET_SRC" ] || [ ! -f "$ZNET_SRC/Z.ShellRunner.pas" ]; then
    echo "Z.ShellRunner.pas not found. Set ZNET_SRC to the zNetV2/source directory." >&2
    exit 2
  fi
fi

if [ ! -f "$LIB_DIR/liblingofuse.so" ]; then
  if [ -f "$LIB_DIR/libLingoFuse.so" ]; then
    ln -s libLingoFuse.so "$LIB_DIR/liblingofuse.so"
  else
    echo "missing $LIB_DIR/liblingofuse.so (run scripts/build_linux.sh --copy-lingofuse <LingoFuse lib dir>)" >&2
    exit 2
  fi
fi

mkdir -p "$UNIT_DIR"
ARGS=(
  -Mdelphi -O2
  "-Fu$ZCORE_DIR"
  "-Fu$ROOT/clients/pascal"
  "-Fu$ROOT/clients/pascal/lf"
  "-FU$UNIT_DIR"
  "-FE$OUT_DIR"
  "-Fl$LIB_DIR"
  "-o$OUT_DIR/paintfe_linux_smoke"
  "$ROOT/tests/paintfe_linux_smoke.pas"
)
if [ -n "$ZNET_SRC" ]; then
  ARGS=("-Fu$ZNET_SRC" "${ARGS[@]}")
fi
"$FPC_BIN" "${ARGS[@]}"
echo "built: $OUT_DIR/paintfe_linux_smoke"
echo "run:   LD_LIBRARY_PATH=\"$LIB_DIR\" $OUT_DIR/paintfe_linux_smoke \"$ROOT\" tests/assets/sample.png Temp/pascal_out.jpg Temp/pascal_smoke.txt"