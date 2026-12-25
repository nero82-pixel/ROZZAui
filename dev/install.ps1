# Copies what changed into the game's AddOns folder and checks every file.
#   & dev\install.ps1                          only install
#   & dev\install.ps1 -Commit <message file>   and commit locally (never pushes)
# Don't redirect git's warnings (2>$null, 2>&1): PowerShell 5.1 then stops here.
param([string]$Commit, [string]$To = 'C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns\ROZZAui')
$ErrorActionPreference = 'Stop'
$src = Split-Path $PSScriptRoot
$files = Get-ChildItem $src -Recurse -File -Include *.lua, *.toc, *.xml, *.tga, *.ttf, *LICENSE.txt | Where-Object { $_.FullName -notmatch '\\(dev|\.git|\.github)\\' }
$n = 0; $bad = 0
foreach ($f in $files) {
  $t = Join-Path $To $f.FullName.Substring($src.Length + 1)
  if ((Test-Path $t) -and (Get-FileHash $t).Hash -eq (Get-FileHash $f.FullName).Hash) { continue }
  $dir = Split-Path $t; if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force $dir | Out-Null }
  Copy-Item $f.FullName $t -Force; $n++
}
foreach ($f in $files) { if ((Get-FileHash (Join-Path $To $f.FullName.Substring($src.Length + 1))).Hash -ne (Get-FileHash $f.FullName).Hash) { $bad++ } }
"installed: copied $n of $($files.Count), mismatches: $bad"
if ($Commit) {
  $git = (Get-Command git -ErrorAction SilentlyContinue).Source
  if (-not $git) { $git = Get-ChildItem "$env:LOCALAPPDATA\GitHubDesktop\app-*\resources\app\git\cmd\git.exe" | Sort-Object LastWriteTime | Select-Object -Last 1 -ExpandProperty FullName }
  $msg = (Resolve-Path $Commit).Path
  & $git -C $src add -A
  & $git -C $src commit -q -F $msg
  & $git -C $src log --oneline -1
  & $git -C $src status --short --branch
}
