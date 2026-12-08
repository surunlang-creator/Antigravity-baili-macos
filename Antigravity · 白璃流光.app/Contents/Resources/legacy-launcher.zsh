#!/bin/zsh
set -u
LOG="$HOME/Library/Logs/Antigravity-Baili"; mkdir -p "$LOG"; exec >>"$LOG/launcher.log" 2>&1
APP_ROOT="$(cd "$(dirname "$0")/.." && pwd)"; RUNTIME="$APP_ROOT/Resources/runtime"; NODE='/usr/local/bin/node'; [[ -x "$NODE" ]] || NODE='/opt/homebrew/bin/node'; [[ -x "$NODE" ]] || NODE="$(command -v node || true)"; [[ -x "$NODE" ]] || { echo 'Node.js 22+ not found'; exit 1; }
export BAILI_ANTIGRAVITY_APP="${BAILI_ANTIGRAVITY_APP:-/Applications/Antigravity.app}"; cd "$RUNTIME" || exit 1; exec "$NODE" launcher.mjs --desktop "$@"
