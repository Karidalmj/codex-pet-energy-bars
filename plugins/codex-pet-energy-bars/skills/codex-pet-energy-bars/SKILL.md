---
name: codex-pet-energy-bars
description: Install, configure, start, stop, diagnose, or explain the W weekly quota bar, Today token usage, and optional weekly-quota-driven pet energy states. Use whenever the user asks about the pet quota bar, token usage, mood states, their colors, dragging behavior, or this plugin.
---

# Codex Pet Energy Bars

This plugin adds one compact local status row to the pet the user already selected:

- `W` is the remaining weekly quota.
- `Today` on the right is the locally recorded token usage since midnight, shown in millions.
- W is a purple bar by default; Today is orange by default. Users can choose both colors during installation.
- W and Today refresh on the same one-minute cadence. Their reads run independently so a quota request failure never freezes Today.
- A failed Codex protocol, authentication, or network response rebuilds the long-lived app-server session automatically before retrying.
- The click-through overlay reads the live pet window position at 60 FPS so the bars follow dragging frame by frame.
- Both legacy and current Codex pet-position schemas are supported. Current builds recover the mascot rectangle from the live native pet windows when the saved state contains only `x` and `y`.
- The companion persists Codex's built-in non-native pet-rendering fallback to remove the new mascot fog. Explain that Codex must be fully restarted once after install or upgrade. The original preference is backed up for uninstall; the app bundle is never edited.
- A private energy pack, when already installed, switches one stable pet through lively `70-100`, drowsy `30-69`, and sleepy `0-29` weekly-energy states. Older five-level packs map to levels 5, 3, and 1.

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
"$PLUGIN_ROOT/scripts/configure-colors.sh" --week "#4C9AFF" --today "#35C759"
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
