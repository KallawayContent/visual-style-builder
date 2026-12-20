#!/bin/sh
# Start Visual Style Builder: http://127.0.0.1:5190 (PORT=5191 ./start.sh for another port). Stop it with Ctrl+C or close the window.
# Mac and Linux. NO_BROWSER=1: do not open the browser.
cd "$(dirname "$0")" || exit 1
ROOT="$PWD"
export PATH="$ROOT/.tools/bin:$ROOT/.tools/node/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"
[ -d app/node_modules ] && [ -f .env ] || { echo "Run the setup first (./setup.sh on a Mac, ./setup-linux.sh on Linux)."; exit 1; }
PORT="${PORT:-5190}"
if [ "$(curl -fs --max-time 2 "http://127.0.0.1:$PORT/api/videos" 2>/dev/null | head -c 1)" = "[" ]; then   # this site answers (a list of videos)
  echo "Visual Style Builder is already running: http://127.0.0.1:$PORT"
  if [ -z "${NO_BROWSER:-}" ]; then (open "http://127.0.0.1:$PORT" || xdg-open "http://127.0.0.1:$PORT") >/dev/null 2>&1; fi
  exit 0
fi
# a port another program uses (curl connects = it is taken; exit code 7 = nothing listens): take the next free one
FIRST="$PORT"
while :; do
  curl -s -o /dev/null --max-time 2 "http://127.0.0.1:$PORT/"; [ $? -eq 7 ] && break
  PORT=$((PORT + 1))
  [ "$PORT" -gt $((FIRST + 20)) ] && { echo "The ports $FIRST-$PORT are all in use. Close some programs, or run: PORT=6190 ./start.sh"; exit 1; }
done
[ "$PORT" != "$FIRST" ] && echo "Port $FIRST is used by another program: using port $PORT."
# yt-dlp (the link downloader) must stay new: the sites change often. Once a day, quietly; no internet = skip.
STAMP="$ROOT/.tools/yt-dlp-updated"
if [ -x "$ROOT/.tools/bin/uv" ] && { [ ! -f "$STAMP" ] || [ -n "$(find "$STAMP" -mmin +1200 2>/dev/null)" ]; }; then
  echo "Updating the link downloader (yt-dlp) ..."
  UV_NO_PROGRESS=1 "$ROOT/.tools/bin/uv" pip install -q --python "$ROOT/.venv/bin/python" -U "yt-dlp[default]" >/dev/null 2>&1 && date > "$STAMP"
fi
echo "Visual Style Builder: http://127.0.0.1:$PORT  (keep this window open while you use the site)"
cd app || exit 1
if [ -n "${NO_BROWSER:-}" ]; then exec npx vite --port "$PORT" --strictPort --host 127.0.0.1
else exec npx vite --port "$PORT" --strictPort --host 127.0.0.1 --open; fi
