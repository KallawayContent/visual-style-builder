# Visual Style Builder: the one-line install for Windows 10 / 11. Paste this line into PowerShell, Command Prompt or Git Bash:
#   powershell -ExecutionPolicy ByPass -c "irm https://raw.githubusercontent.com/KallawayContent/visual-style-builder/main/install.ps1 | iex"
# It needs no admin rights, no git, no Python and no Node.js. It downloads the code into %USERPROFILE%\visual-style-builder
# ($env:VSB_DIR for another folder), runs setup.ps1 (it brings its own Python, Node.js and FFmpeg), then starts the site
# ($env:NO_START=1 to skip that). Running it again updates the code and keeps your analyzed videos (data\) and the installed tools.
# $env:VSB_REF = a branch, tag or commit to install (default: main).
& {
  $ErrorActionPreference = "Stop"
  $ProgressPreference = "SilentlyContinue"
  try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 } catch {}
  $Dir = if ($env:VSB_DIR) { $env:VSB_DIR } else { Join-Path $HOME "visual-style-builder" }
  $Ref = if ($env:VSB_REF) { $env:VSB_REF } else { "main" }
  Write-Host "Visual Style Builder: installing into $Dir" -ForegroundColor Cyan
  $Tmp = Join-Path ([IO.Path]::GetTempPath()) ("vsb-" + [guid]::NewGuid().ToString("N"))
  New-Item -ItemType Directory -Force -Path $Tmp | Out-Null
  try {
    $Zip = Join-Path $Tmp "vsb.zip"
    Invoke-WebRequest -UseBasicParsing "https://github.com/KallawayContent/visual-style-builder/archive/$Ref.zip" -OutFile $Zip
    Expand-Archive -LiteralPath $Zip -DestinationPath $Tmp -Force
    $Src = Get-ChildItem -LiteralPath $Tmp -Directory | Select-Object -First 1
    New-Item -ItemType Directory -Force -Path $Dir | Out-Null
    Copy-Item -Path (Join-Path $Src.FullName "*") -Destination $Dir -Recurse -Force
  } catch {
    Write-Host "The download did not work: $($_.Exception.Message). Check the internet connection and paste the line again." -ForegroundColor Red
    return
  } finally { Remove-Item -Recurse -Force $Tmp -ErrorAction SilentlyContinue }
  # Start-Process, not "& powershell": the child writes straight to this window. With "&", Windows PowerShell 5.1 turns every
  # line a program writes to stderr into an error when the output is captured (an AI agent, a CI log) and the install stops.
  $PS = Join-Path $env:SystemRoot "System32\WindowsPowerShell\v1.0\powershell.exe"
  $Setup = Start-Process -FilePath $PS -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$(Join-Path $Dir 'setup.ps1')`"" -NoNewWindow -Wait -PassThru
  if ($Setup.ExitCode) { Write-Host "The setup stopped (see the message above). Fix it, then paste the line again." -ForegroundColor Red; return }
  if (-not $env:NO_START) { Start-Process -FilePath $PS -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$(Join-Path $Dir 'start.ps1')`"" -NoNewWindow -Wait }
}
