#!/bin/zsh
set -eu

LABEL="com.codex.pet-energy-bars"
DOMAIN="gui/$(id -u)"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
RUNTIME_INSTALLER="$PLUGIN_ROOT/runtime/install.sh"

if [[ ! -f "$PLIST" && -x "$RUNTIME_INSTALLER" ]]; then
  "$RUNTIME_INSTALLER" --quiet
fi

if [[ -f "$PLIST" ]]; then
  launchctl bootstrap "$DOMAIN" "$PLIST" >/dev/null 2>&1 || true
  launchctl kickstart -k "$DOMAIN/$LABEL" >/dev/null 2>&1 || true
fi
