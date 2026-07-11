---
name: codex-pet-energy-bars
description: Install, configure, start, stop, diagnose, or explain the W weekly and 5H quota bars above a Codex pet. Use whenever the user asks about pet quota bars, their colors, dragging behavior, or this plugin.
---

# Codex Pet Energy Bars

This plugin adds two local quota bars to the pet the user already selected:

- `W` is the remaining weekly quota.
- `5H` is the remaining five-hour quota.
- Users choose both colors during installation. Each label uses the same color as its bar.
- The click-through overlay reads the live pet window position at 60 FPS so the bars follow dragging frame by frame.

The companion reads rate limits from the authenticated local Codex app-server. Never ask the user for `OPENAI_API_KEY`.

The public plugin ships no pet manifest, spritesheet, preview, or mascot artwork. Never install or select a pet on the user's behalf. Optional energy packs already present in the user's private local data may continue to work, but they are not part of this plugin.

## Manage the companion

First run `"$PLUGIN_ROOT/scripts/status.sh"`.

If the companion is not installed, run `"$PLUGIN_ROOT/runtime/install.sh"`. A first installation opens color choices when no saved configuration exists. The first release supports macOS 13 or newer.

To choose both colors again:

```sh
"$PLUGIN_ROOT/scripts/configure-colors.sh" --prompt
```

To set exact hex colors non-interactively and restart the overlay:

```sh
"$PLUGIN_ROOT/scripts/configure-colors.sh" --week "#4C9AFF" --five-hour "#35C759"
```

To inspect the saved colors:

```sh
"$HOME/.local/share/codex-pet-energy-bars/bin/codex-pet-energy-bars" --show-colors
```

To restart an installed companion:

```sh
launchctl kickstart -k "gui/$(id -u)/com.codex.pet-energy-bars"
```

To inspect current quota values without showing the overlay:

```sh
"$HOME/.local/share/codex-pet-energy-bars/bin/codex-pet-energy-bars" --once
```

Keep the overlay transparent, shadow-free, non-activating, and click-through. Preserve the 60 FPS position timer and the live pet-window origin lookup. Never modify the Codex application bundle or place pet assets in the public plugin.
