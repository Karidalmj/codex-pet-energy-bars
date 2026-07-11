#!/bin/zsh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CODEX="${CODEX_BINARY:-}"
if [[ -z "$CODEX" ]]; then
  for candidate in \
    "/Applications/ChatGPT.app/Contents/Resources/codex" \
    "/Applications/Codex.app/Contents/Resources/codex" \
    "/opt/homebrew/bin/codex" \
    "/usr/local/bin/codex"; do
    if [[ -x "$candidate" ]]; then CODEX="$candidate"; break; fi
  done
fi
if [[ -z "$CODEX" ]]; then
  echo "Codex executable not found." >&2
  exit 1
fi

COLOR_CONFIGURATOR="$ROOT/plugins/codex-pet-energy-bars/scripts/configure-colors.sh"
if [[ -t 0 && -t 1 ]]; then
  "$COLOR_CONFIGURATOR" --prompt
else
  "$COLOR_CONFIGURATOR"
fi

"$ROOT/scripts/install-runtime-macos.sh"
"$CODEX" plugin marketplace add "$ROOT" >/dev/null 2>&1 || true
"$CODEX" plugin add "codex-pet-energy-bars@codex-pet-energy-bars" --json >/dev/null 2>&1 || true
echo "Codex plugin installed. Restart or resume Codex to load its startup hook."
