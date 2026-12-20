#!/bin/sh
# Visual Style Builder: the one-line install for a Mac (macOS 12 or newer) or Linux. Paste this into Terminal:
#   curl -fsSL https://raw.githubusercontent.com/KallawayContent/visual-style-builder/main/install.sh | sh
# It needs nothing installed first (no git, no Homebrew, no Xcode tools, no Python, no password). It downloads the code into
# ~/visual-style-builder (VSB_DIR=... for another folder), runs the setup (setup.sh on a Mac, setup-linux.sh on Linux), then
# starts the site (NO_START=1 to skip that). Running it again updates the code and keeps your analyzed videos (data/) and the tools.
# VSB_REF=... installs a branch, tag or commit (default: main).
# (All in one function: the shell reads the whole function before it runs a line, so a program that reads the pipe cannot eat it.)
vsb_install() {
  set -e
  DIR="${VSB_DIR:-$HOME/visual-style-builder}"
  REF="${VSB_REF:-main}"
  OS="$(uname)"
  case "$OS" in Darwin|Linux) ;; *) echo "This line is for a Mac or Linux. On Windows, see the README."; return 1 ;; esac
  printf '\033[36mVisual Style Builder: installing into %s\033[0m\n' "$DIR"
  TMP="$(mktemp -d)"
  if ! curl -fsSL --retry 3 "https://github.com/KallawayContent/visual-style-builder/archive/$REF.tar.gz" | tar -xz -C "$TMP"; then
    printf '\033[31mThe download did not work.\033[0m Check the internet connection and paste the line again.\n'; return 1
  fi
  mkdir -p "$DIR"
  cp -R "$TMP"/visual-style-builder-*/. "$DIR"/
  rm -rf "${TMP:?}"
  if [ "$OS" = Darwin ]; then zsh "$DIR/setup.sh" < /dev/null || return 1
  else bash "$DIR/setup-linux.sh" < /dev/null || return 1; fi
  [ -n "${NO_START:-}" ] && return 0
  if [ -t 1 ] && [ -r /dev/tty ]; then exec sh "$DIR/start.sh" < /dev/tty; else exec sh "$DIR/start.sh" < /dev/null; fi
}
vsb_install "$@"
