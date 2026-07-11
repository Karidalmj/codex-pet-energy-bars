---
name: codex-pet-energy-bars
description: Install, start, stop, diagnose, or explain the W weekly and 5H quota energy bars above a Codex pet. Use whenever the user asks about pet energy, quota bars, pet low-energy moods, or this plugin.
---

# Codex Pet Energy Bars

This plugin pairs any Codex pet with two local quota bars:

- `W` is the remaining weekly quota and is purple.
- `5H` is the remaining five-hour quota and is orange.
- The `5H` balance controls five animated pet-body states: energized, steady, tired, drained, and exhausted.

The companion reads rate limits from the authenticated local Codex app-server. Never ask the user for `OPENAI_API_KEY`.

Xiaoling is installed as one stable custom pet (`custom:xiaoling`). Its five complete v2 atlases live inside one internal energy collection. A threshold change atomically replaces the active atlas for that stable pet ID and reloads only the avatar renderer, so Codex Settings shows one Xiaoling rather than five separate variants.

## Manage the companion

First run `"$PLUGIN_ROOT/scripts/status.sh"`.

If the companion is not installed, run `"$PLUGIN_ROOT/runtime/install.sh"`. The runtime is bundled inside the plugin so GitHub Marketplace installs are self-contained. The first release supports macOS 13 or newer.

To restart an installed companion:

```sh
launchctl kickstart -k "gui/$(id -u)/com.codex.pet-energy-bars"
```

To inspect current quota values without showing the overlay:

```sh
"$HOME/.local/share/codex-pet-energy-bars/bin/codex-pet-energy-bars" --once
```

To test an installed animation pack at a specific level:

```sh
"$HOME/.local/share/codex-pet-energy-bars/bin/codex-pet-energy-bars" --set-energy-level 1
```

Keep the bar overlay click-through. Never modify the Codex application bundle. Before a single-pet energy collection manages an existing custom pet, preserve its original files in the companion backup directory so uninstall can restore them. Do not install level-specific pet IDs or change `selected-avatar-id` between energy levels.
