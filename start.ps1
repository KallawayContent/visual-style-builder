# Start Visual Style Builder on Windows: http://127.0.0.1:5190 ($env:PORT for another port). Stop it with Ctrl+C or close the window.
$ErrorActionPreference = "Continue"
Set-Location -LiteralPath $PSScriptRoot
$Root = (Get-Location).Path
# the private copies of setup.ps1 first on the PATH (the window may be older than the setup, so its PATH may not know them)
$env:Path = (Join-Path $Root ".tools\bin") + ";" + (Join-Path $Root ".tools\node") + ";" + $env:Path
if (-not ((Test-Path app\node_modules) -and (Test-Path .env))) { Write-Host "Run setup.cmd first." -ForegroundColor Red; exit 1 }
$port = if ($env:PORT) { [int]$env:PORT } else { 5190 }

function Answers($p) {
  try { $r = Invoke-WebRequest -UseBasicParsing -TimeoutSec 2 -Uri "http://127.0.0.1:$p/api/videos" -ErrorAction Stop; return ($r.StatusCode -eq 200 -and "$($r.Content)".TrimStart().StartsWith("[")) } catch { return $false }
}
function Free($p) {
  try { $l = New-Object System.Net.Sockets.TcpListener ([Net.IPAddress]::Parse("127.0.0.1")), $p; $l.Start(); $l.Stop(); return $true } catch { return $false }
}
if (Answers $port) {
  Write-Host "Visual Style Builder is already running: http://127.0.0.1:$port" -ForegroundColor Green
  if (-not $env:NO_BROWSER) { Start-Process "http://127.0.0.1:$port" }
  exit 0
}
if (-not (Free $port)) {
  $first = $port
  while (-not (Free $port) -and $port -lt $first + 20) { $port++ }
  if (-not (Free $port)) { Write-Host "The ports $first-$port are all in use. Close some programs, or set another port: `$env:PORT=6190" -ForegroundColor Red; exit 1 }
  Write-Host "Port $first is used by another program: using port $port." -ForegroundColor Yellow
}

# yt-dlp (the link downloader) must stay new: the sites change often. Once a day, quietly; no internet = skip.
$Stamp = Join-Path $Root ".tools\yt-dlp-updated"
$Uv = Join-Path $Root ".tools\bin\uv.exe"
if ((Test-Path $Uv) -and (-not (Test-Path $Stamp) -or ((Get-Date) - (Get-Item $Stamp).LastWriteTime).TotalHours -gt 20)) {
  Write-Host "Updating the link downloader (yt-dlp) ..."
  $env:UV_NO_PROGRESS = "1"
  & $Uv pip install -q --python (Join-Path $Root ".venv\Scripts\python.exe") -U "yt-dlp[default]" 2>&1 | Out-Null
  if ($LASTEXITCODE -eq 0) { Set-Content -LiteralPath $Stamp -Value (Get-Date -Format o) }
}

Write-Host "Visual Style Builder: http://127.0.0.1:$port  (keep this window open while you use the site)" -ForegroundColor Green
Set-Location app
$open = if ($env:NO_BROWSER) { @() } else { @("--open") }
& npx.cmd vite --port $port --strictPort --host 127.0.0.1 @open
