---
name: codex-pet-energy-bars
description: Install, configure, start, stop, diagnose, or explain the W weekly and 5H quota bars, Today token usage, reset time, and optional quota-driven pet energy states. Use whenever the user asks about pet quota bars, token usage, reset time, mood states, their colors, dragging behavior, or this plugin.
---

# Codex Pet Energy Bars

This plugin adds two local quota bars to the pet the user already selected:

- `W` is the remaining weekly quota.
- `5H` is the remaining five-hour quota.
- `Today` below the pet is the locally recorded token usage since midnight, shown in millions.
- The right footer shows the authoritative 5H reset time in local time.
- Users choose both colors during installation. W and Today share the weekly color; 5H and its reset time share the five-hour color.
- The click-through overlay reads the live pet window position at 60 FPS so the bars follow dragging frame by frame.
- A private energy pack, when already installed, switches one stable pet through lively `70-100`, drowsy `30-69`, and sleepy `0-29` states. Older five-level packs map to levels 5, 3, and 1.

The companion reads rate limits from the authenticated local Codex app-server. Never ask the user for `OPENAI_API_KEY`.

The Today counter reads only `token_count` metadata from active and archived local Codex session JSONL files. It does not read conversation text. It sums `last_token_usage.total_tokens` from local 00:00 through now and uses the same composite-event deduplication as the CodexQuota desktop widget. Explain that it is the total recorded on this Mac, not an account-wide total across other devices.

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

To inspect today's locally recorded token total:

```sh
"$HOME/.local/share/codex-pet-energy-bars/bin/codex-pet-energy-bars" --today-tokens
```

Keep the overlay transparent, shadow-free, non-activating, and click-through. Preserve the 60 FPS position timer and the live pet-window origin lookup. Never modify the Codex application bundle or place pet assets in the public plugin.
