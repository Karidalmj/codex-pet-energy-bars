#!/bin/zsh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
exec "$ROOT/plugins/codex-pet-energy-bars/runtime/install.sh" "$@"
