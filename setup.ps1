# Visual Style Builder: one-time setup on Windows 10 / 11 (x64 or ARM). Safe to run again: every step skips what is already done.
# Run it by double-clicking setup.cmd, or:  powershell -ExecutionPolicy Bypass -File setup.ps1
# It needs NO admin rights and nothing installed first (no Python, no Node.js, no winget, no git): it downloads its own copies of
# Python 3.12 (with uv), Node.js and FFmpeg into .tools\ inside this folder, so deleting the folder removes everything.
# Windows uses the PORTABLE analyzer (analyzer/portable.py): EasyOCR, OpenCV, Robust Video Matting, faster-whisper instead of the
# Apple Vision tools of the Mac version. About 4 GB. WHISPER_MODEL=small.en (or another faster-whisper model) for better word timing.
# Windows on ARM: Python and its libraries run as x64 programs (Windows emulates them), because PyTorch has no full ARM build.

# "Continue", not "Stop": in Windows PowerShell 5.1 a program that writes to stderr would stop the whole setup under "Stop".
# Every step checks its own result instead.
$ErrorActionPreference = "Continue"
$ProgressPreference = "SilentlyContinue"
try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 } catch {}
Set-Location -LiteralPath $PSScriptRoot
$Root = (Get-Location).Path
$T = Join-Path $Root ".tools"
$Bin = Join-Path $T "bin"
$NodeDir = Join-Path $T "node"
function Step($m) { Write-Host "`n==> $m" -ForegroundColor Cyan }
function Ok($m)   { Write-Host "    ok $m" -ForegroundColor Green }
function Warn($m) { Write-Host "    $m" -ForegroundColor Yellow }
function Fail($m) { Write-Host "`nSETUP STOPPED: $m`n" -ForegroundColor Red; exit 1 }
# the Windows tools by full path: Git Bash puts its own curl and tar first on the PATH, and Git's tar cannot open a zip
$Curl = Join-Path $env:SystemRoot "System32\curl.exe"
$Tar  = Join-Path $env:SystemRoot "System32\tar.exe"
function Get-File($url, $out) {
  if (Test-Path -LiteralPath $Curl) {
    & $Curl -fsSL --retry 3 --retry-delay 2 -o $out $url
    if ($LASTEXITCODE -eq 0 -and (Test-Path -LiteralPath $out)) { return $true }
  }
  try { Invoke-WebRequest -UseBasicParsing -Uri $url -OutFile $out -ErrorAction Stop; return $true } catch { return $false }
}
# a small text file (a checksum list), through a file on disk: Windows PowerShell 5.1 returns some downloads as bytes, not text
function Get-Text($url) {
  $f = Join-Path $T ("txt-" + [guid]::NewGuid().ToString("N"))
  try { if (Get-File $url $f) { return [IO.File]::ReadAllText($f) } else { return $null } } finally { Remove-Item -Force $f -ErrorAction SilentlyContinue }
}
function Sha-Ok($file, $sha) {
  $have = (Get-FileHash -Algorithm SHA256 -LiteralPath $file).Hash
  if ($have -eq "$sha".Trim().ToUpper()) { return $true }
  Write-Host "    checksum of $(Split-Path -Leaf $file): $have, expected $sha" -ForegroundColor Yellow; return $false
}
function Expand-Zip($zip, $dest) {
  New-Item -ItemType Directory -Force -Path $dest | Out-Null
  if (Test-Path -LiteralPath $Tar) { & $Tar -xf $zip -C $dest; if ($LASTEXITCODE -eq 0) { return $true } }
  try { Expand-Archive -LiteralPath $zip -DestinationPath $dest -Force -ErrorAction Stop; return $true } catch { return $false }
}
$env:Path = "$Bin;$NodeDir;" + $env:Path

Step "1/7 This computer"
$Arch = $null
try { $Arch = (Get-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Environment" -ErrorAction Stop).PROCESSOR_ARCHITECTURE } catch {}
if (-not $Arch) { $Arch = if ($env:PROCESSOR_ARCHITEW6432) { $env:PROCESSOR_ARCHITEW6432 } else { $env:PROCESSOR_ARCHITECTURE } }
$IsArm = ($Arch -eq "ARM64")
if (-not $IsArm -and $Arch -ne "AMD64") { Fail "This computer is $Arch. The Visual Style Builder needs a 64-bit Windows (x64 or ARM64)." }
$Win = [Environment]::OSVersion.Version
if ($Win.Major -lt 10) { Fail "Windows $Win is too old: Windows 10 or 11 is needed." }
$FreeGB = $null
try { $FreeGB = [math]::Floor((New-Object System.IO.DriveInfo ([System.IO.Path]::GetPathRoot($Root))).AvailableFreeSpace / 1GB) } catch {}
if ($FreeGB -ne $null -and $FreeGB -lt 5) { Fail "Only $FreeGB GB free on this disk. The setup needs about 5 GB. Free some space, then run setup.cmd again." }
New-Item -ItemType Directory -Force -Path $Bin | Out-Null
Ok ("Windows $Win, $Arch" + $(if ($FreeGB -ne $null) { ", $FreeGB GB free" } else { "" }) + $(if ($IsArm) { " (Python runs as x64 under Windows' emulation)" } else { "" }))

Step "2/7 uv (the Python installer, a private copy in .tools\)"
$Uv = Join-Path $Bin "uv.exe"
if (-not (Test-Path -LiteralPath $Uv)) {
  $UvName = if ($IsArm) { "uv-aarch64-pc-windows-msvc.zip" } else { "uv-x86_64-pc-windows-msvc.zip" }
  $UvUrl = "https://github.com/astral-sh/uv/releases/latest/download/$UvName"
  $Zip = Join-Path $T $UvName
  if (-not (Get-File $UvUrl $Zip)) { Fail "uv did not download. Check the internet connection and run setup.cmd again." }
  $Sum = Get-Text "$UvUrl.sha256"
  if ($Sum -and -not (Sha-Ok $Zip ($Sum.Trim() -split "\s+")[0])) { Remove-Item -Force $Zip; Fail "The uv download is damaged (wrong checksum). Run setup.cmd again." }
  $Tmp = Join-Path $T "uv-tmp"
  if (-not (Expand-Zip $Zip $Tmp)) { Fail "The uv download did not unpack. Run setup.cmd again." }
  Get-ChildItem -LiteralPath $Tmp -Recurse -Filter "uv*.exe" | ForEach-Object { Copy-Item -LiteralPath $_.FullName -Destination $Bin -Force }
  Remove-Item -Recurse -Force $Tmp, $Zip -ErrorAction SilentlyContinue
}
& $Uv --version | Out-Null
if ($LASTEXITCODE) { Fail "uv does not run on this computer. Delete the .tools folder and run setup.cmd again." }
Ok (& $Uv --version)

Step "3/7 Python 3.12 (a private copy in .tools\, never the Python of the computer)"
$env:UV_PYTHON_INSTALL_DIR = Join-Path $T "python"
$env:UV_PYTHON_PREFERENCE = "only-managed"
$env:UV_NO_PROGRESS = "1"
$VPy = Join-Path $Root ".venv\Scripts\python.exe"
$PyReq = "cpython-3.12-windows-x86_64-none"   # x64 on every PC (on ARM too: PyTorch + EasyOCR have no Windows ARM builds)
$ok = $false
if (Test-Path -LiteralPath $VPy) { & $VPy -c "import sys; sys.exit(0 if sys.version_info[:2] == (3, 12) else 1)"; $ok = ($LASTEXITCODE -eq 0) }
if (-not $ok) {
  Remove-Item -Recurse -Force (Join-Path $Root ".venv") -ErrorAction SilentlyContinue
  & $Uv venv -q --python $PyReq .venv
  if ($LASTEXITCODE -or -not (Test-Path -LiteralPath $VPy)) { Fail "Python 3.12 did not install (uv venv). Check the internet connection and run setup.cmd again." }
}
Ok (& $VPy --version)

Step "4/7 Python libraries (PyTorch, EasyOCR, faster-whisper, yt-dlp: about 2 GB)"
& $Uv pip install -q --python $VPy -r requirements-portable.txt
if ($LASTEXITCODE) { Fail "The Python libraries did not install (see the error above). Check the internet connection and run setup.cmd again." }
& $VPy -c "import torch, torchvision, easyocr, cv2, faster_whisper, yt_dlp"
if ($LASTEXITCODE) {
  Fail ("A library does not load (see the error above). A 'DLL load failed' error means the Microsoft Visual C++ runtime is missing: " +
        "install it from https://aka.ms/vs/17/release/vc_redist.x64.exe (it asks for the computer's password), then run setup.cmd again.")
}
Ok "the libraries"

Step "5/7 Node.js + FFmpeg (private copies in .tools\)"
$NodeExe = Join-Path $NodeDir "node.exe"
if (-not (Test-Path -LiteralPath $NodeExe)) {
  $NA = if ($IsArm) { "win-arm64" } else { "win-x64" }
  $Sums = Get-Text "https://nodejs.org/dist/latest-v22.x/SHASUMS256.txt"
  if (-not $Sums) { Fail "nodejs.org did not answer. Check the internet connection and run setup.cmd again." }
  $Line = ($Sums -split "`n" | Where-Object { $_ -match " node-v[\d.]+-$NA\.zip$" } | Select-Object -First 1)
  if (-not $Line) { Fail "No Node.js download for $NA was found. Run setup.cmd again later." }
  $NSha, $NFile = ($Line.Trim() -split "\s+")
  $Zip = Join-Path $T $NFile
  if (-not (Get-File "https://nodejs.org/dist/latest-v22.x/$NFile" $Zip)) { Fail "Node.js did not download. Run setup.cmd again." }
  if (-not (Sha-Ok $Zip $NSha)) { Remove-Item -Force $Zip; Fail "The Node.js download is damaged (wrong checksum). Run setup.cmd again." }
  $Tmp = Join-Path $T "node-tmp"
  if (-not (Expand-Zip $Zip $Tmp)) { Fail "The Node.js download did not unpack. Run setup.cmd again." }
  Remove-Item -Recurse -Force $NodeDir -ErrorAction SilentlyContinue
  Move-Item -LiteralPath (Get-ChildItem -LiteralPath $Tmp -Directory | Select-Object -First 1).FullName -Destination $NodeDir
  Remove-Item -Recurse -Force $Tmp, $Zip -ErrorAction SilentlyContinue
}
& $NodeExe --version | Out-Null
if ($LASTEXITCODE) { Fail "Node.js does not run on this computer. Delete the .tools folder and run setup.cmd again." }
Ok ("node " + (& $NodeExe --version))
$FF = Join-Path $Bin "ffmpeg.exe"
if (-not ((Test-Path -LiteralPath $FF) -and (Test-Path -LiteralPath (Join-Path $Bin "ffprobe.exe")))) {
  $FA = if ($IsArm) { "winarm64" } else { "win64" }
  $FName = "ffmpeg-master-latest-$FA-gpl-shared.zip"
  $Base = "https://github.com/BtbN/FFmpeg-Builds/releases/download/latest"
  $Zip = Join-Path $T $FName
  if (-not (Get-File "$Base/$FName" $Zip)) { Fail "FFmpeg did not download. Check the internet connection and run setup.cmd again." }
  $Sums = Get-Text "$Base/checksums.sha256"
  $FLine = if ($Sums) { $Sums -split "`n" | Where-Object { $_ -match [regex]::Escape($FName) } | Select-Object -First 1 } else { $null }
  if ($FLine -and -not (Sha-Ok $Zip ($FLine.Trim() -split "\s+")[0])) { Remove-Item -Force $Zip; Fail "The FFmpeg download is damaged (or it changed during the download). Run setup.cmd again." }
  $Tmp = Join-Path $T "ffmpeg-tmp"
  if (-not (Expand-Zip $Zip $Tmp)) { Fail "The FFmpeg download did not unpack. Run setup.cmd again." }
  $FBin = Get-ChildItem -LiteralPath $Tmp -Recurse -Filter "ffmpeg.exe" | Select-Object -First 1
  if (-not $FBin) { Fail "The FFmpeg download has no ffmpeg.exe. Run setup.cmd again." }
  Get-ChildItem -LiteralPath $FBin.DirectoryName | ForEach-Object { Copy-Item -LiteralPath $_.FullName -Destination $Bin -Force }
  Remove-Item -Recurse -Force $Tmp, $Zip -ErrorAction SilentlyContinue
}
& $FF -version | Out-Null
if ($LASTEXITCODE) { Fail "FFmpeg does not run on this computer. Delete the .tools folder and run setup.cmd again." }
Ok "ffmpeg, ffprobe"

Step "6/7 The models (text reading, faces, speech, person cut-out)"
$env:SM_WHISPER = if ($env:WHISPER_MODEL) { $env:WHISPER_MODEL } else { "base.en" }
& $VPy analyzer\portable.py warmup
if ($LASTEXITCODE) { Fail "A model did not download (see the error above). Check the internet connection and run setup.cmd again." }
Ok "models"

Step "7/7 The web app"
Push-Location app
& (Join-Path $NodeDir "npm.cmd") ci --no-audit --no-fund --loglevel=error
$npm = $LASTEXITCODE
Pop-Location
if ($npm) { Fail "npm ci failed (see the error above). Check the internet connection and run setup.cmd again." }
New-Item -ItemType Directory -Force -Path data, uploads, app\public | Out-Null
if (-not (Test-Path app\public\data)) { New-Item -ItemType Junction -Path app\public\data -Target (Join-Path $Root "data") | Out-Null }
# .env: UTF-8 without a BOM (a user name such as José must survive). No SM_PY on Windows: the site finds .venv\Scripts\python.exe itself.
[IO.File]::WriteAllLines((Join-Path $Root ".env"), [string[]]@("SM_WHISPER=""$($env:SM_WHISPER)"""), (New-Object Text.UTF8Encoding($false)))
Ok "app\node_modules, data\ (linked into the site), .env"

Write-Host "`nSetup is done. Start the site with start.cmd (double-click it in $Root)`n" -ForegroundColor Green
exit 0
