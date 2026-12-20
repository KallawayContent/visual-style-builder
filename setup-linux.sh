#!/usr/bin/env bash
# Visual Style Builder: one-time setup on Linux (x86_64 or arm64, glibc). Safe to run again: every step skips what is already done.
# It needs no root and no system packages besides curl, tar and xz: it downloads its own copies of Python 3.12 (with uv), Node.js
# and FFmpeg into .tools/ inside this folder, so deleting the folder removes everything. Linux uses the PORTABLE analyzer
# (analyzer/portable.py), like Windows. About 4 GB. WHISPER_MODEL=small.en for more exact word timing.
set -e
cd "$(dirname "$0")"
ROOT="$PWD"
T="$ROOT/.tools"
mkdir -p "$T/bin"
export PATH="$T/bin:$T/node/bin:$PATH"
export UV_PYTHON_INSTALL_DIR="$T/python" UV_PYTHON_PREFERENCE=only-managed UV_NO_PROGRESS=1
step() { printf '\n\033[36m==> %s\033[0m\n' "$1"; }
ok()   { printf '    \033[32mok\033[0m %s\n' "$1"; }
fail() { printf '\n\033[31mSETUP STOPPED:\033[0m %s\n\n' "$1"; exit 1; }
sha_ok() { [ "$(sha256sum "$1" | cut -d' ' -f1)" = "$2" ]; }

step "1/7 This computer"
[ "$(uname)" = Linux ] || fail "This script is for Linux. On a Mac run ./setup.sh; on Windows run setup.cmd."
case "$(uname -m)" in
  x86_64|amd64) NA=x64; FA=linux64 ;;
  aarch64|arm64) NA=arm64; FA=linuxarm64 ;;
  *) fail "This computer is $(uname -m). The Visual Style Builder needs a 64-bit Linux (x86_64 or arm64)." ;;
esac
for c in curl tar xz; do command -v "$c" >/dev/null || fail "'$c' is missing. Install it with your package manager (for example: sudo apt install $c), then run the setup again."; done
FREE=$(df -Pk "$ROOT" | awk 'NR==2 {print int($4/1048576)}')
[ "${FREE:-99}" -ge 5 ] || fail "Only ${FREE} GB free on this disk. The setup needs about 5 GB."
ok "Linux $(uname -m), ${FREE} GB free"

step "2/7 uv + Python 3.12 (private copies in .tools/)"
if [ ! -x "$T/bin/uv" ]; then
  curl -LsSf https://astral.sh/uv/install.sh | env UV_UNMANAGED_INSTALL="$T/bin" sh >/dev/null 2>&1 || fail "uv (the Python installer) did not download. Check the internet connection and run the setup again."
fi
if ! .venv/bin/python -c "import sys; sys.exit(0 if sys.version_info[:2] == (3, 12) else 1)" >/dev/null 2>&1; then
  rm -rf .venv
  uv venv -q --python 3.12 .venv || fail "Python 3.12 did not install (uv venv). Run the setup again."
fi
ok "$(.venv/bin/python --version)"

step "3/7 Python libraries (PyTorch for the CPU, EasyOCR, faster-whisper, yt-dlp: about 2 GB)"
# PyTorch from its CPU index: the default Linux build brings about 3 GB of NVIDIA libraries that most computers cannot use
uv pip install -q --python .venv/bin/python torch torchvision --index-url https://download.pytorch.org/whl/cpu || fail "PyTorch did not install (see the error above). Run the setup again."
uv pip install -q --python .venv/bin/python -r requirements-portable.txt || fail "The Python libraries did not install (see the error above). Run the setup again."
.venv/bin/python -c "import torch, torchvision, easyocr, cv2, faster_whisper, yt_dlp" || fail "A library does not load (see the error above)."
ok "the libraries"

step "4/7 Node.js (a private copy in .tools/)"
if [ ! -x "$T/node/bin/node" ]; then
  SUMS=$(curl -fsSL https://nodejs.org/dist/latest-v22.x/SHASUMS256.txt) || fail "nodejs.org did not answer. Check the internet connection and run the setup again."
  LINE=$(printf '%s\n' "$SUMS" | grep " node-v.*-linux-$NA.tar.xz$" | head -1)
  NSHA=${LINE%% *}; NF=${LINE##* }
  curl -fL --retry 3 -o "$T/$NF" "https://nodejs.org/dist/latest-v22.x/$NF" || fail "Node.js did not download. Run the setup again."
  sha_ok "$T/$NF" "$NSHA" || fail "The Node.js download is damaged (wrong checksum). Run the setup again."
  mkdir -p "$T/node" && tar -xJf "$T/$NF" -C "$T/node" --strip-components 1 && rm -f "$T/$NF"
fi
"$T/node/bin/node" --version >/dev/null || fail "Node.js does not run on this computer."
ok "node $("$T/node/bin/node" --version)"

step "5/7 FFmpeg (a private copy in .tools/)"
if ! { [ -x "$T/bin/ffmpeg" ] && [ -x "$T/bin/ffprobe" ]; }; then
  BASE=https://github.com/BtbN/FFmpeg-Builds/releases/download/latest
  FN="ffmpeg-master-latest-$FA-gpl.tar.xz"
  curl -fL --retry 3 -o "$T/$FN" "$BASE/$FN" || fail "FFmpeg did not download. Check the internet connection and run the setup again."
  FSHA=$(curl -fsSL "$BASE/checksums.sha256" | grep " $FN$" | cut -d' ' -f1 || true)
  [ -z "$FSHA" ] || sha_ok "$T/$FN" "$FSHA" || fail "The FFmpeg download is damaged (or it changed during the download). Run the setup again."
  mkdir -p "$T/ffmpeg" && tar -xJf "$T/$FN" -C "$T/ffmpeg" --strip-components 1 && rm -f "$T/$FN"
  cp "$T/ffmpeg/bin/ffmpeg" "$T/ffmpeg/bin/ffprobe" "$T/bin/" && rm -rf "${T:?}/ffmpeg"
fi
"$T/bin/ffmpeg" -version >/dev/null || fail "FFmpeg does not run on this computer."
ok "ffmpeg, ffprobe"

step "6/7 The models (text reading, faces, speech, person cut-out)"
export SM_WHISPER="${WHISPER_MODEL:-base.en}"
.venv/bin/python analyzer/portable.py warmup || fail "A model did not download (see the error above). Check the internet connection and run the setup again."
ok "models"

step "7/7 The web app"
(cd app && npm ci --no-audit --no-fund --loglevel=error) || fail "npm ci failed (see the error above). Run the setup again."
mkdir -p data uploads app/public
[ -L app/public/data ] || ln -s ../../data app/public/data
printf 'SM_PY="%s"\nSM_WHISPER="%s"\n' "$ROOT/.venv/bin/python" "$SM_WHISPER" > .env
chmod +x start.sh setup-linux.sh 2>/dev/null || true
ok "app/node_modules, data/, .env"

printf '\n\033[32mSetup is done.\033[0m Start the site with:  ./start.sh\n\n'
