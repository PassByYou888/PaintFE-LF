param(
  [string]$Lazbuild = '',
  [switch]$Clean
)
# Build the two PaintFE-LF Lazarus/FPC demos with lazbuild.
# Outputs go to Binary\_1510_PaintFE_CLI.exe and Binary\_1511_PaintFE_Studio.exe.
$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $PSScriptRoot
if (-not $Lazbuild) {
  if ($env:LAZBUILD) { $Lazbuild = $env:LAZBUILD }
  elseif (Get-Command lazbuild -ErrorAction SilentlyContinue) { $Lazbuild = (Get-Command lazbuild).Source }
  elseif (Test-Path -LiteralPath (Join-Path $env:SystemDrive 'lazarus\lazbuild.exe')) { $Lazbuild = Join-Path $env:SystemDrive 'lazarus\lazbuild.exe' }
  else { throw 'lazbuild not found: install Lazarus/FPC and pass -Lazbuild <path>' }
}
if ($Clean) {
  $temp = Join-Path $Root 'demos\Temp\dcu'
  if (Test-Path -LiteralPath $temp) { Remove-Item -LiteralPath $temp -Recurse -Force }
}
$projects = @(
  'demos\_1510_PaintFE_CLI\PaintFE_CLI.lpi',
  'demos\_1511_PaintFE_Studio\PaintFE_Studio.lpi'
)
$binary = Join-Path $Root 'Binary'
New-Item -ItemType Directory -Force -Path $binary | Out-Null
foreach ($p in $projects) {
  $lpi = Join-Path $Root $p
  Write-Output "== Building $p"
  & $Lazbuild $lpi --build-all
  if ($LASTEXITCODE -ne 0) { throw "Build failed ($LASTEXITCODE): $p" }
}
$runtime = @('LingoFuse64.dll', 'z_ipc_64.dll', 'mimalloc64.dll', 'mimalloc-redirect.dll')
foreach ($name in $runtime) {
  $src = Join-Path $Root ('deploy\' + $name)
  $dst = Join-Path $binary $name
  if ((Test-Path -LiteralPath $src) -and (-not (Test-Path -LiteralPath $dst))) { Copy-Item -LiteralPath $src -Destination $dst -Force }
  elseif (-not (Test-Path -LiteralPath $dst)) {
    Write-Warning "runtime DLL missing in Binary: $name (run scripts\fetch_runtime.ps1 -Source <LingoFuse binary directory>)"
  }
}
if (-not (Test-Path -LiteralPath (Join-Path $binary 'engine\PaintFE.exe'))) {
  Write-Warning 'engine missing in Binary\engine\PaintFE.exe (run scripts\fetch_engine.py --platform windows-x64)'
}
foreach ($name in @('_1510_PaintFE_CLI.exe', '_1511_PaintFE_Studio.exe')) {
  $exe = Join-Path $binary $name
  if (-not (Test-Path -LiteralPath $exe)) { throw "Expected output missing: $exe" }
  $item = Get-Item -LiteralPath $exe
  Write-Output ("Built {0} ({1:N0} bytes)" -f $name, $item.Length)
}
Write-Output 'All PaintFE-LF demo projects built.'