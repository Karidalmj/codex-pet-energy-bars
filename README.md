# Codex Pet Energy Bars

Add live Codex quota bars to the pet you already use.

- **W** — remaining weekly quota.
- **5H** — remaining five-hour quota.
- **Your colors** — choose one color for each bar during installation; the `W` and `5H` labels always match their bars.
- **Frame-by-frame dragging** — a transparent, click-through overlay follows the live pet window at 60 FPS.

The plugin uses the authenticated local Codex app-server. It needs no `OPENAI_API_KEY`, stores no credentials, and makes no network request of its own.

## Bring your own pet

This repository intentionally ships no pet artwork, spritesheet, pet manifest, mascot preview, or built-in pet selection. Installation adds only the two bars to whichever Codex pet the user already selected. It does not create, replace, or select a pet.

Optional private energy packs already installed on a user's computer can still react to the 5H level, but they remain local and are not part of this GitHub project.

## Color selection

The installer asks separately for the W and 5H colors. Available presets are Purple, Orange, Blue, Teal, Green, Pink, Red, and Gold. Clone-based installation also accepts any six-digit hex color.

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

Restart the overlay:

```sh
launchctl kickstart -k "gui/$(id -u)/com.codex.pet-energy-bars"
```

Uninstall the visual companion:

```sh
./scripts/uninstall.sh
```

## Privacy and behavior

- Reads only `account/rateLimits/read` from the authenticated local Codex app-server.
- Uses the same root quota snapshot and 60-second refresh cadence as Codex Settings.
- Rejects intermittent reset-window jumps instead of flashing incorrect 99/100 values.
- Replaces percentages with `—` after authoritative quota data becomes stale.
- Reads the pet bounds from `~/.codex/.codex-global-state.json` and the live pet window position.
- Tracks the pet at 60 FPS so horizontal and vertical drag deltas are applied one-for-one.
- Draws in a separate transparent, shadow-free, mouse-pass-through window.
- Installs no pet files and does not change `selected-avatar-id` in a fresh installation.
- Does not patch, inject into, or modify the Codex application bundle.

## Develop and test

```sh
swift test
swift run codex-pet-energy-bars --once
swift run codex-pet-energy-bars --mock-5h-used 85 --mock-week-used 45
swift run codex-pet-energy-bars --render-preview /tmp/quota-bars.png
```

`scripts/build-energy-pack.py` remains available as an optional developer tool for user-owned local packs. The repository contains no input pet art or generated pet output.

## Project layout

- `plugins/codex-pet-energy-bars/runtime/` — native macOS companion and quota client
- `plugins/codex-pet-energy-bars/scripts/configure-colors.sh` — first-run and later color selection
- `Tests/` — quota parsing, colors, energy thresholds, and 60 FPS tracking tests
- `plugins/` — Codex plugin, management skill, and startup hook
- `.agents/plugins/marketplace.json` — marketplace catalog
- `scripts/` — install, launch, optional pack builder, and uninstall helpers

## License

MIT
