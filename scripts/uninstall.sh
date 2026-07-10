#!/bin/zsh
set -u

LABEL="com.codex.pet-energy-bars"
DOMAIN="gui/$(id -u)"
launchctl bootout "$DOMAIN/$LABEL" >/dev/null 2>&1 || true
rm -f "$HOME/Library/LaunchAgents/$LABEL.plist"
rm -rf "$HOME/.local/share/codex-pet-energy-bars"
echo "Energy-bar companion removed. Remove the Codex plugin separately if desired."
