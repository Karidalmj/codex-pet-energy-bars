#!/bin/zsh
set -u

LABEL="com.codex.pet-energy-bars"
DOMAIN="gui/$(id -u)"
BIN="$HOME/.local/share/codex-pet-energy-bars/bin/codex-pet-energy-bars"
if [[ -x "$BIN" ]]; then
  "$BIN" --restore-base-pet >/dev/null 2>&1 || true
fi
launchctl bootout "$DOMAIN/$LABEL" >/dev/null 2>&1 || true
rm -f "$HOME/Library/LaunchAgents/$LABEL.plist"
for level in 1 2 3 4 5; do
  rm -rf "${CODEX_HOME:-$HOME/.codex}/pets/xiaoling-energy-$level"
done
rm -rf "$HOME/.local/share/codex-pet-energy-bars"
echo "Energy-bar companion removed. Remove the Codex plugin separately if desired."
