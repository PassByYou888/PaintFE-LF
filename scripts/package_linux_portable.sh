#!/usr/bin/env bash
# 组装 PaintFE-LF 独立工具便携包（Linux x86_64）。
# 用法：bash scripts/package_linux_portable.sh [--bin build/paintfe_gui/PaintFE] [--version 0.2.1] [--out dist]
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BIN="$ROOT/build/paintfe_gui/PaintFE"
VERSION="0.2.1"
OUT_DIR="$ROOT/dist"

while [ $# -gt 0 ]; do
  case "$1" in
    --bin) BIN="${2:?--bin needs a file}"; shift 2 ;;
    --version) VERSION="${2:?--version needs a value}"; shift 2 ;;
    --out) OUT_DIR="${2:?--out needs a directory}"; shift 2 ;;
    -h|--help) sed -n '2,4p' "$0"; exit 0 ;;
    *) echo "unknown argument: $1" >&2; exit 2 ;;
  esac
done

if [ ! -x "$BIN" ]; then
  echo "PaintFE binary not executable: $BIN" >&2
  exit 1
fi

STAGE="$OUT_DIR/stage"
PKG="PaintFE-LF-$VERSION-linux-x86_64"
DEST="$STAGE/PaintFE-LF"
rm -rf "$STAGE"
mkdir -p "$DEST/docs" "$DEST/assets"

cp "$BIN" "$DEST/PaintFE"
chmod 755 "$DEST/PaintFE"
cp "$ROOT/paintfe-lf" "$DEST/paintfe-lf"
chmod 755 "$DEST/paintfe-lf"
cp "$ROOT/README.md" "$DEST/README.md"
cp "$ROOT/LICENSE" "$DEST/LICENSE"
cp "$ROOT/LICENSE_OVERVIEW.md" "$DEST/LICENSE_OVERVIEW.md"
cp "$ROOT/THIRD_PARTY_NOTICES.md" "$DEST/THIRD_PARTY_NOTICES.md"
cp "$ROOT/docs/PRODUCT.md" "$DEST/docs/PRODUCT.md"
cp "$ROOT/docs/HOST_EDITOR_INTEGRATION.md" "$DEST/docs/HOST_EDITOR_INTEGRATION.md"
if [ -f "$ROOT/tests/assets/sample.png" ]; then
  cp "$ROOT/tests/assets/sample.png" "$DEST/assets/sample.png"
fi
printf '%s\n' "$VERSION" > "$DEST/VERSION"

OUT="$OUT_DIR/$PKG.tar.gz"
tar -C "$STAGE" -czf "$OUT" "PaintFE-LF"
rm -rf "$STAGE"
echo "created $OUT"
wc -c "$OUT"
sha256sum "$OUT"
