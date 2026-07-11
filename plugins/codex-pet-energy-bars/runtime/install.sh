#!/bin/zsh
set -euo pipefail

RUNTIME_ROOT="$(cd "$(dirname "$0")" && pwd)"
PLUGIN_ROOT="$(cd "$RUNTIME_ROOT/.." && pwd)"
DEST="$HOME/.local/share/codex-pet-energy-bars"
BIN_DIR="$DEST/bin"
PACKS_ROOT="$DEST/energy-packs"
STATE_ROOT="$DEST/state"
ACTIVE_LEVEL_ROOT="$STATE_ROOT/active-levels"
MANAGED_PETS_ROOT="$STATE_ROOT/managed-pets"
BACKUPS_ROOT="$DEST/backups"
PETS_ROOT="${CODEX_HOME:-$HOME/.codex}/pets"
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
  rm -rf "$PACKS_ROOT"
  mkdir -p "$PACKS_ROOT" "$ACTIVE_LEVEL_ROOT" "$MANAGED_PETS_ROOT" "$BACKUPS_ROOT" "$PETS_ROOT"
  cp -R "$PLUGIN_ROOT/energy-packs/." "$PACKS_ROOT/"

  for pack in "$PACKS_ROOT"/*(N); do
    manifest="$pack/pack.json"
    [[ -f "$manifest" ]] || continue
    schema_version="$(/usr/bin/plutil -extract schemaVersion raw "$manifest" 2>/dev/null || echo 1)"
    [[ "$schema_version" -ge 2 ]] || continue

    pet_id="$(/usr/bin/plutil -extract petID raw "$manifest")"
    pet_manifest_rel="$(/usr/bin/plutil -extract petManifest raw "$manifest")"
    default_level="$(/usr/bin/plutil -extract defaultLevel raw "$manifest")"
    source_pet_manifest="$pack/$pet_manifest_rel"
    spritesheet_rel="$(/usr/bin/plutil -extract spritesheetPath raw "$source_pet_manifest")"
    default_asset_rel="$(/usr/bin/plutil -extract "levels.$default_level" raw "$manifest")"
    pet_dir="$PETS_ROOT/$pet_id"
    backup_dir="$BACKUPS_ROOT/$pet_id"
    managed_marker="$MANAGED_PETS_ROOT/$pet_id"

    if [[ -d "$pet_dir" && ! -f "$managed_marker" && ! -d "$backup_dir" ]]; then
      cp -R "$pet_dir" "$backup_dir"
    fi

    mkdir -p "$pet_dir" "$(dirname "$pet_dir/$spritesheet_rel")"
    cp "$source_pet_manifest" "$pet_dir/pet.json"
    if [[ ! -f "$pet_dir/$spritesheet_rel" ]]; then
      cp "$pack/$default_asset_rel" "$pet_dir/$spritesheet_rel"
    fi
    rm -f "$ACTIVE_LEVEL_ROOT/$pet_id.level"
    printf '%s\n' "$pet_id" > "$managed_marker"
  done

  # Keep the user's currently visible legacy state while moving it onto the
  # one stable pet ID, then remove the five obsolete Settings entries.
  "$BIN_DIR/codex-pet-energy-bars" --migrate-energy-packs
  for pack in "$PACKS_ROOT"/*(N); do
    manifest="$pack/pack.json"
    [[ -f "$manifest" ]] || continue
    schema_version="$(/usr/bin/plutil -extract schemaVersion raw "$manifest" 2>/dev/null || echo 1)"
    for level in 1 2 3 4 5; do
      if [[ "$schema_version" -ge 2 ]]; then
        legacy_id="$(/usr/bin/plutil -extract "legacyPetIDs.$level" raw "$manifest" 2>/dev/null || true)"
      else
        legacy_id="$(/usr/bin/plutil -extract "levels.$level" raw "$manifest" 2>/dev/null || true)"
      fi
      [[ -n "$legacy_id" ]] && rm -rf "$PETS_ROOT/$legacy_id"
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

plugin_version="$(/usr/bin/plutil -extract version raw "$PLUGIN_ROOT/.codex-plugin/plugin.json" 2>/dev/null || true)"
if [[ -n "$plugin_version" ]]; then
  printf '%s\n' "$plugin_version" > "$DEST/plugin-version"
fi

if [[ "$QUIET" != "--quiet" ]]; then
  echo "Energy bars installed and running. Xiaoling now appears as one five-state pet."
fi
