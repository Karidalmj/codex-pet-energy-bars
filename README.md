# Codex Pet Energy Bars

Add live Codex quota bars to the pet you already use.

- **W** — remaining weekly quota.
- **5H** — remaining five-hour quota.
- **Today** — tokens recorded by Codex on this Mac since local midnight, displayed in millions (`M`).
- **5H reset** — the current five-hour quota reset time in local time.
- **Your colors** — choose one color for each bar during installation; W, Today, 5H, and its reset time automatically use the matching color.
- **Frame-by-frame dragging** — a transparent, click-through overlay follows the live pet window at 60 FPS.

The plugin uses the authenticated local Codex app-server. It needs no `OPENAI_API_KEY`, stores no credentials, and makes no network request of its own.

## Bring your own pet

This repository intentionally ships no pet artwork, spritesheet, pet manifest, mascot preview, or built-in pet selection. Installation adds only the quota overlay to whichever Codex pet the user already selected. It does not create, replace, or select a pet.

Optional private energy packs already installed on a user's computer can react to the 5H level in three clear bands, but they remain local and are not part of this GitHub project:

- **70%–100%:** lively and alert.
- **30%–70%:** calm and mildly drowsy.
- **0%–30%:** curled up and nearly asleep.

The public plugin keeps compatibility with older five-level private packs by mapping the three bands to their high, middle, and low assets.

## Color selection

The installer asks separately for the W and 5H colors. Available presets are Purple, Orange, Blue, Teal, Green, Pink, Red, and Gold. Clone-based installation also accepts any six-digit hex color. The Today text inherits W's color, and the 5H reset time inherits 5H's color.

Defaults are purple `#8C5CF5` for W and orange `#F57D14` for 5H. The selection is saved at:

```text
~/.local/share/codex-pet-energy-bars/config/colors.json
```

## Requirements

- macOS 13 or newer
- Codex desktop or ChatGPT desktop with Codex signed in
- Swift 5.9 or newer for source installation
- The Codex pet overlay enabled

## Install from GitHub

Use a shallow clone so only the current pet-free release is downloaded:

```sh
git clone --depth 1 https://github.com/Karidalmj/codex-pet-energy-bars.git
cd codex-pet-energy-bars
./scripts/install.sh
```

The installer asks for the W color and then the 5H color before starting the companion. The bars attach to the currently selected pet automatically.

## Install as a Codex marketplace

```sh
codex plugin marketplace add Karidalmj/codex-pet-energy-bars
codex plugin add codex-pet-energy-bars@codex-pet-energy-bars
```

On the first Codex startup or resume, the plugin opens two native macOS color choices and then installs the companion. Automated or headless installation falls back to the purple/orange defaults.

For the current local checkout:

```sh
codex plugin marketplace add "$PWD"
codex plugin add codex-pet-energy-bars@codex-pet-energy-bars
```

## Change colors later

From a clone, reopen the two interactive choices:

```sh
./plugins/codex-pet-energy-bars/scripts/configure-colors.sh --prompt
```

Or set exact colors directly:

```sh
./plugins/codex-pet-energy-bars/scripts/configure-colors.sh \
  --week "#4C9AFF" \
  --five-hour "#35C759"
```

The running overlay restarts automatically after this script saves a new selection.

## Useful commands

Read the authoritative quota snapshot:

```sh
~/.local/share/codex-pet-energy-bars/bin/codex-pet-energy-bars --once
```

Show the saved colors:

```sh
~/.local/share/codex-pet-energy-bars/bin/codex-pet-energy-bars --show-colors
```

Inspect the locally recorded token total for today:

```sh
~/.local/share/codex-pet-energy-bars/bin/codex-pet-energy-bars --today-tokens
```

Restart the overlay:

```sh
launchctl kickstart -k "gui/$(id -u)/com.codex.pet-energy-bars"
```

Uninstall the visual companion:

```sh
./scripts/uninstall.sh
```

## Privacy and behavior

- Reads `account/rateLimits/read` from the authenticated local Codex app-server for W, 5H, and the 5H reset time.
- Reads only `token_count` metadata from active and archived local Codex session JSONL files to calculate Today; it never reads prompt or response text.
- Today is a machine-local count from local 00:00 through the current moment, not an account-wide total from other computers or devices.
- It matches the CodexQuota desktop widget's backend: sum `last_token_usage.total_tokens` and deduplicate by timestamp, per-request tokens, cumulative tokens, and limit ID.
- Uses the same root quota snapshot and 60-second refresh cadence as Codex Settings.
- Rejects intermittent reset-window jumps instead of flashing incorrect 99/100 values.
- Replaces percentages with `—` after authoritative quota data becomes stale.
- Reads the pet bounds from `~/.codex/.codex-global-state.json` and the live pet window position.
- Tracks the pet at 60 FPS so horizontal and vertical drag deltas are applied one-for-one.
- Draws in a separate transparent, shadow-free, mouse-pass-through window.
- Places Today and the 5H reset time in a compact strip below the pet while preserving exact pet alignment during dragging.
- Installs no pet files and does not change `selected-avatar-id` in a fresh installation.
- Switches an already-installed private energy pack through three distinct 5H bands without creating extra pet entries.
- Does not patch, inject into, or modify the Codex application bundle.

## Develop and test

```sh
swift test
swift run codex-pet-energy-bars --once
swift run codex-pet-energy-bars --today-tokens
swift run codex-pet-energy-bars --mock-5h-used 85 --mock-week-used 45
swift run codex-pet-energy-bars --render-preview /tmp/quota-bars.png
```

`scripts/build-energy-pack.py` remains available as an optional developer tool for user-owned local packs. The repository contains no input pet art or generated pet output.

## Project layout

- `plugins/codex-pet-energy-bars/runtime/` — native macOS companion and quota client
- `plugins/codex-pet-energy-bars/scripts/configure-colors.sh` — first-run and later color selection
- `Tests/` — quota parsing, daily-token aggregation, colors, three energy thresholds, legacy-pack compatibility, and 60 FPS tracking tests
- `plugins/` — Codex plugin, management skill, and startup hook
- `.agents/plugins/marketplace.json` — marketplace catalog
- `scripts/` — install, launch, optional pack builder, and uninstall helpers

## License

MIT
