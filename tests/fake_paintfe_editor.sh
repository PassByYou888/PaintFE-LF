#!/usr/bin/env bash
# Minimal stand-in for the modified PaintFE GUI for PaintFE.Editor.Host unit tests.
# Modes (via FAKE_EDITOR_MODE): ok (default) | cancel | nometa
set -euo pipefail
input=""
out=""
meta=""
while [ "$#" -gt 0 ]; do
  case "$1" in
    --return-output) out="${2:?}"; shift 2 ;;
    --return-meta) meta="${2:?}"; shift 2 ;;
    --return-format|--return-quality) shift 2 ;;
    --*) shift ;;
    *) input="$1"; shift ;;
  esac
done
[ -n "$meta" ] || exit 2
mode="${FAKE_EDITOR_MODE:-ok}"
if [ "$mode" = "cancel" ]; then
  printf '{"version":1,"status":"cancelled","output":null,"source":null,"format":null,"width":null,"height":null,"bytes":null,"message":"window closed before return","unix_ms":0}\n' > "$meta"
  exit 0
fi
if [ "$mode" = "nometa" ]; then
  exit 0
fi
[ -n "$input" ] && [ -n "$out" ] || exit 2
cp "$input" "$out"
size="$(stat -c%s "$out")"
printf '{"version":1,"status":"ok","output":"%s","source":"%s","format":"png","width":960,"height":640,"bytes":%s,"message":"","unix_ms":0}\n' "$out" "$input" "$size" > "$meta"
exit 0