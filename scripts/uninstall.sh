#!/bin/zsh
set -u

LABEL="com.codex.pet-energy-bars"
DOMAIN="gui/$(id -u)"
DEST="$HOME/.local/share/codex-pet-energy-bars"
BIN="$DEST/bin/codex-pet-energy-bars"
PETS_ROOT="${CODEX_HOME:-$HOME/.codex}/pets"

if [[ -x "$BIN" ]]; then
  "$BIN" --restore-base-pet >/dev/null 2>&1 || true
fi
launchctl bootout "$DOMAIN/$LABEL" >/dev/null 2>&1 || true
if [[ -x "$BIN" ]]; then
  "$BIN" --restore-native-pet-rendering >/dev/null 2>&1 || true
fi
rm -f "$HOME/Library/LaunchAgents/$LABEL.plist"

# Remove obsolete schema-1 variants even when uninstalling an upgraded copy.
for pack in "$DEST"/energy-packs/*(N); do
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

# Restore every pet that existed before the companion began managing it.
for marker in "$DEST"/state/managed-pets/*(N); do
  pet_id="${marker:t}"
  pet_dir="$PETS_ROOT/$pet_id"
  backup_dir="$DEST/backups/$pet_id"
  rm -rf "$pet_dir"
  if [[ -d "$backup_dir" ]]; then
    cp -R "$backup_dir" "$pet_dir"
  fi
done

if [[ -x "$BIN" ]]; then
  "$BIN" --reload-avatar >/dev/null 2>&1 || true
fi
rm -rf "$DEST"
echo "Energy-bar companion removed. Original pets were restored; remove the Codex plugin separately if desired."
