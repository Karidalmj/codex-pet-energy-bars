# Codex Pet Energy Bars

Turn Codex quota into visible energy for any Codex pet.

The companion places two small, click-through bars above the pet:

- **W** — remaining weekly quota, in purple.
- **5H** — remaining five-hour quota, in orange.
- **Five animated energy states** — the pet's own pose, face, ears, tail, and movement change as the 5H balance falls.

It uses the authenticated Codex app-server on your Mac. **No `OPENAI_API_KEY` is needed**, no credentials are stored, and the Codex application bundle is never modified. The bundled Xiaoling pack appears as one pet in Codex Settings while keeping all five validated animation atlases inside one internal energy collection.

![Five energy states demonstrated with 小灵](docs/xiaoling-energy-states.png)

## Energy states

| 5H remaining | State | Pet treatment |
|---:|---|---|
| 80–100% | Energized | Perked ears, bright eyes, light bounce, lively tail |
| 60–79% | Steady | Relaxed breathing, blink, gentle tail sway |
| 40–59% | Tired | Half-lidded eyes, slumped shoulders, slower head and tail |
| 20–39% | Drained | Drooped ears, low posture, heavy nodding loop |
| 0–19% | Exhausted | Sits low, closes eyes, sinks into a brief doze |

Every state is a coherent six-frame loop. There are no `zzz` marks, floating icons, shadows, or external mood overlays.

## Requirements

- macOS 13 or newer
- Codex desktop or ChatGPT desktop with Codex signed in
- Swift 5.9 or newer for source installation
- The Codex pet overlay enabled

The first release is macOS-only because the visual companion uses AppKit. The quota model and parser are platform-neutral, so Windows and Linux front ends can be added later.

## Install from a clone

```sh
git clone https://github.com/Karidalmj/codex-pet-energy-bars.git
cd codex-pet-energy-bars
./scripts/install.sh
```

Open or resume a Codex task after installation. The plugin startup hook keeps the local companion running. The bars follow the active pet automatically. When Xiaoling is selected, its stable `custom:xiaoling` identity stays selected while the bundled collection swaps its active v2 atlas at the 5H thresholds.

Upgrading from the first release automatically migrates `xiaoling-energy-1` through `xiaoling-energy-5` back into the single Xiaoling entry and removes those five obsolete entries from Pet Settings.

## Install as a Codex marketplace

Once this repository is published, users can add it directly:

```sh
codex plugin marketplace add Karidalmj/codex-pet-energy-bars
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

Preview a specific installed energy level:

```sh
~/.local/share/codex-pet-energy-bars/bin/codex-pet-energy-bars --set-energy-level 1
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
- Uses the same root Codex quota snapshot and 60-second refresh cadence as Codex Settings, never a separately metered model bucket.
- Reuses one long-lived Codex quota connection and rejects isolated reset-window jumps before they can reach the bars.
- Replaces percentages with `—` after two missed refresh cycles without authoritative quota data, rather than displaying a stale value indefinitely.
- Reads the pet's bounds from `~/.codex/.codex-global-state.json`.
- Draws in a separate transparent, mouse-pass-through window and follows pet movement at 30 Hz.
- Keeps one stable pet ID and atomically replaces only that pet's active atlas when its energy threshold changes, then reloads the dedicated pet renderer without restarting the Codex main application.
- Makes no network request of its own and stores no quota history.
- Does not patch, inject into, or modify the Codex application.
- Backs up the original custom pet before managing its atlas and restores it during uninstall.

## Develop and test

```sh
swift test
swift run codex-pet-energy-bars --once
swift run codex-pet-energy-bars --mock-5h-used 85 --mock-week-used 45
swift run codex-pet-energy-bars --render-preview /tmp/energy-states.png
```

The mock mode is useful for checking bar values without consuming quota. The included Xiaoling QA artifacts contain all five animated loops.

## Project layout

- `plugins/codex-pet-energy-bars/runtime/` — self-contained native macOS companion and quota client
- `plugins/codex-pet-energy-bars/energy-packs/` — single-pet collections containing five internal animation atlases
- `pet-energy-pack/xiaoling/qa/` — rendered previews, structural validations, and visual review
- `Tests/` — energy thresholds, quota parsing, and overlay geometry tests
- `plugins/` — Codex plugin, skill, and startup hook
- `.agents/plugins/marketplace.json` — installable marketplace catalog
- `scripts/` — install, launch, and uninstall helpers

The W/5H bars work with any Codex pet. Animated body-state switching requires a matching energy pack; Xiaoling's pack is included, and `scripts/build-energy-pack.py` is the reference builder for adding another pet.

## License

MIT
