#!/bin/zsh
set -euo pipefail

RUNTIME_ROOT="$(cd "$(dirname "$0")" && pwd)"
PLUGIN_ROOT="$(cd "$RUNTIME_ROOT/.." && pwd)"
DEST="$HOME/.local/share/codex-pet-energy-bars"
BIN_DIR="$DEST/bin"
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

swift build -c release --package-path "$RUNTIME_ROOT"
mkdir -p "$BIN_DIR" "$HOME/Library/LaunchAgents" "$DEST/logs"
install -m 755 "$RUNTIME_ROOT/.build/release/codex-pet-energy-bars" "$BIN_DIR/codex-pet-energy-bars"

if [[ -d "$PLUGIN_ROOT/energy-packs" ]]; then
  rm -rf "$DEST/energy-packs"
  mkdir -p "$DEST/energy-packs"
  cp -R "$PLUGIN_ROOT/energy-packs/." "$DEST/energy-packs/"
  for pack in "$PLUGIN_ROOT"/energy-packs/*; do
    [[ -d "$pack/levels" ]] || continue
    for level_dir in "$pack"/levels/*; do
      [[ -f "$level_dir/pet.json" && -f "$level_dir/spritesheet.webp" ]] || continue
      pet_id="$(/usr/bin/plutil -extract id raw "$level_dir/pet.json")"
      pet_dir="${CODEX_HOME:-$HOME/.codex}/pets/$pet_id"
      mkdir -p "$pet_dir"
      cp "$level_dir/pet.json" "$pet_dir/pet.json"
      cp "$level_dir/spritesheet.webp" "$pet_dir/spritesheet.webp"
    done
  done
fi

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

if [[ "$QUIET" != "--quiet" ]]; then
  echo "Energy bars installed and running."
fi
