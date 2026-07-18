#!/bin/zsh
set -euo pipefail

RUNTIME_ROOT="$(cd "$(dirname "$0")" && pwd)"
PLUGIN_ROOT="$(cd "$RUNTIME_ROOT/.." && pwd)"
DEST="$HOME/.local/share/codex-pet-energy-bars"
BIN_DIR="$DEST/bin"
BUILD_ROOT="$DEST/build"
COLOR_CONFIG="$DEST/config/colors.json"
COLOR_CONFIGURATOR="$PLUGIN_ROOT/scripts/configure-colors.sh"
LABEL="com.codex.pet-energy-bars"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
DOMAIN="gui/$(id -u)"
QUIET="${1:-}"

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "Codex Pet Energy Bars currently supports macOS only." >&2
  exit 1
fi
if [[ "$QUIET" != "--quiet" ]]; then
  echo "Building the macOS energy-bar companion…"
fi

if [[ ! -f "$COLOR_CONFIG" ]]; then
  if [[ "${CODEX_PET_NONINTERACTIVE:-0}" == "1" ]]; then
    CODEX_PET_SKIP_RESTART=1 "$COLOR_CONFIGURATOR" --defaults
  else
    CODEX_PET_SKIP_RESTART=1 "$COLOR_CONFIGURATOR" --gui
  fi
fi

swift build -c release --package-path "$RUNTIME_ROOT" --scratch-path "$BUILD_ROOT"
mkdir -p "$BIN_DIR" "$HOME/Library/LaunchAgents" "$DEST/logs"
install -m 755 "$BUILD_ROOT/release/codex-pet-energy-bars" "$BIN_DIR/codex-pet-energy-bars"
"$BIN_DIR/codex-pet-energy-bars" --prepare-shadowless-pet >/dev/null 2>&1 || true

sed \
  -e "s|__PROGRAM__|$BIN_DIR/codex-pet-energy-bars|g" \
  -e "s|__STDOUT__|$DEST/logs/stdout.log|g" \
  -e "s|__STDERR__|$DEST/logs/stderr.log|g" \
  "$RUNTIME_ROOT/com.codex.pet-energy-bars.plist.in" > "$PLIST"

launchctl bootout "$DOMAIN/$LABEL" >/dev/null 2>&1 || true
for attempt in 1 2 3; do
  if launchctl bootstrap "$DOMAIN" "$PLIST" >/dev/null 2>&1; then break; fi
  sleep 1
done
if ! launchctl print "$DOMAIN/$LABEL" >/dev/null 2>&1; then
  echo "Could not start the energy-bar LaunchAgent." >&2
  exit 1
fi
launchctl kickstart -k "$DOMAIN/$LABEL"

plugin_version="$(/usr/bin/plutil -extract version raw "$PLUGIN_ROOT/.codex-plugin/plugin.json" 2>/dev/null || true)"
if [[ -n "$plugin_version" ]]; then
  printf '%s\n' "$plugin_version" > "$DEST/plugin-version"
fi

if [[ "$QUIET" != "--quiet" ]]; then
  echo "Energy bars installed and running on the currently selected pet."
fi
