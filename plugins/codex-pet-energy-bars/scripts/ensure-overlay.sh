#!/bin/zsh
set -eu

LABEL="com.codex.pet-energy-bars"
DOMAIN="gui/$(id -u)"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
RUNTIME_INSTALLER="$PLUGIN_ROOT/runtime/install.sh"
DEST="$HOME/.local/share/codex-pet-energy-bars"
BIN="$DEST/bin/codex-pet-energy-bars"
INSTALLED_VERSION_FILE="$DEST/plugin-version"
EXPECTED_VERSION="$(/usr/bin/plutil -extract version raw "$PLUGIN_ROOT/.codex-plugin/plugin.json" 2>/dev/null || true)"
INSTALLED_VERSION=""
if [[ -f "$INSTALLED_VERSION_FILE" ]]; then
  INSTALLED_VERSION="$(<"$INSTALLED_VERSION_FILE")"
fi

if [[ ( ! -f "$PLIST" || ! -x "$BIN" || "$EXPECTED_VERSION" != "$INSTALLED_VERSION" ) && -x "$RUNTIME_INSTALLER" ]]; then
  "$RUNTIME_INSTALLER" --quiet
fi

if [[ -f "$PLIST" ]]; then
  launchctl bootstrap "$DOMAIN" "$PLIST" >/dev/null 2>&1 || true
  launchctl kickstart -k "$DOMAIN/$LABEL" >/dev/null 2>&1 || true
fi
