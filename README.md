# Codex Pet Energy Bars

Turn Codex quota into visible energy for any Codex pet.

The companion places two small, click-through bars above the pet:

- **W** — remaining weekly quota, in purple.
- **5H** — remaining five-hour quota, in orange.
- **Five moods** — the pet becomes increasingly muted and sleepy as the 5H balance falls.

It uses the authenticated Codex app-server on your Mac. **No `OPENAI_API_KEY` is needed**, no credentials are stored, and Codex application files and pet spritesheets are never modified.

![Five energy states demonstrated with 小灵](docs/xiaoling-energy-states.png)

## Energy states

| 5H remaining | State | Pet treatment |
|---:|---|---|
| 80–100% | Energized | Clear, full energy |
| 60–79% | Steady | Tiny status mark |
| 40–59% | Tired | `z` sleep mark |
| 20–39% | Drained | `zz` sleep mark |
| 0–19% | Exhausted | `zzz` sleep mark |

## Requirements

- macOS 13 or newer
- Codex desktop or ChatGPT desktop with Codex signed in
- Swift 5.9 or newer for source installation
- The Codex pet overlay enabled

The first release is macOS-only because the visual companion uses AppKit. The quota model and parser are platform-neutral, so Windows and Linux front ends can be added later.

## Install from a clone

```sh
git clone <your-repository-url>
cd codex-pet-energy-bars
./scripts/install.sh
```

Open or resume a Codex task after installation. The plugin startup hook keeps the local companion running. Moving or changing pets requires no reconfiguration; the overlay follows the active pet automatically.

## Install as a Codex marketplace

Once this repository is published, users can add it directly:

```sh
codex plugin marketplace add OWNER/codex-pet-energy-bars
codex plugin add codex-pet-energy-bars@codex-pet-energy-bars
```

For the current local checkout:

```sh
codex plugin marketplace add "$PWD"
codex plugin add codex-pet-energy-bars@codex-pet-energy-bars
```

The plugin contains its own native runtime. On the first Codex startup or resume after marketplace installation, its trusted startup hook builds and installs the companion automatically. `scripts/install.sh` performs the same setup immediately for a cloned checkout.

## Useful commands

Read the current quota snapshot:

```sh
~/.local/share/codex-pet-energy-bars/bin/codex-pet-energy-bars --once
```

Restart the overlay:

```sh
launchctl kickstart -k "gui/$(id -u)/com.codex.pet-energy-bars"
```

Uninstall the visual companion:

```sh
./scripts/uninstall.sh
```

## Privacy and safety

- Reads only `account/rateLimits/read` from the local Codex app-server.
- Reads the pet's bounds from `~/.codex/.codex-global-state.json`.
- Draws in a separate transparent, mouse-pass-through window and follows pet movement at 30 Hz.
- Makes no network request of its own and stores no quota history.
- Does not patch, inject into, or modify the Codex application.

## Develop and test

```sh
swift test
swift run codex-pet-energy-bars --once
swift run codex-pet-energy-bars --mock-5h-used 85 --mock-week-used 45
swift run codex-pet-energy-bars --render-preview /tmp/energy-states.png
```

The mock mode is useful for visually checking each mood without consuming quota.

## Project layout

- `plugins/codex-pet-energy-bars/runtime/` — self-contained native macOS companion and quota client
- `Tests/` — energy thresholds, quota parsing, and overlay geometry tests
- `plugins/` — Codex plugin, skill, and startup hook
- `.agents/plugins/marketplace.json` — installable marketplace catalog
- `scripts/` — install, launch, and uninstall helpers

## License

MIT
