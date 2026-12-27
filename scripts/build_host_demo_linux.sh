#!/usr/bin/env bash
# 构建 Lazarus/FPC 宿主编辑器 Demo（demos/_1512_PaintFE_HostEditor）。
# 用法：bash scripts/build_host_demo_linux.sh
# 产物：build/host_demo/PaintFEHost（附带 assets/sample.png）
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
if ! command -v lazbuild >/dev/null 2>&1; then
  echo "未找到 lazbuild，请先安装 Lazarus（含 LCL GTK2 组件）" >&2
  exit 1
fi

mkdir -p "$ROOT/build/host_demo/units" "$ROOT/build/host_demo/assets"
cp "$ROOT/tests/assets/sample.png" "$ROOT/build/host_demo/assets/sample.png"

echo "== lazbuild demos/_1512_PaintFE_HostEditor/PaintFEHost.lpi"
(
  cd "$ROOT/demos/_1512_PaintFE_HostEditor"
  lazbuild --build-all PaintFEHost.lpi
)
ls -l "$ROOT/build/host_demo/PaintFEHost"
echo
echo "运行示例："
echo "  $ROOT/build/host_demo/PaintFEHost \\"
echo "    --editor=$ROOT/build/paintfe_gui/PaintFE \\"
echo "    --image=$ROOT/build/host_demo/assets/sample.png"