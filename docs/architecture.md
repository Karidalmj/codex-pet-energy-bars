# Architecture

Codex Pet Energy Bars is an external, pet-agnostic companion. The public plugin never installs a pet or modifies the Codex application bundle.

```text
Codex app-server ── account/rateLimits/read ──► authoritative quota model
                                                           │
saved W/5H colors ─────────────────────────────────────────┤
                                                           ▼
Codex global state + live pet window ─────────► transparent AppKit overlay
                                                  W bar + 5H bar
                                                  60 FPS tracking
                                                           │
                                                           ▼
                                               user's existing pet
                                                (never bundled)
```

## Quota source

The companion starts one long-lived local `codex app-server`, completes its initialization handshake once, and reuses that session for `account/rateLimits/read`. It accepts only the root `rateLimits` snapshot rendered by Codex Settings. The shorter window is assigned to 5H and the longer window to W.

Quota refreshes every 60 seconds, matching Codex Settings. Requests never overlap and transient failures retry once on the existing session. Within one reset window, used quota may only increase. A changed reset window must appear in three consecutive reads before replacing the accepted snapshot, which filters intermittent reset responses. After two missed refresh cycles, the displayed values change to `—` instead of presenting stale data.

## User-selected colors

The first GitHub installation asks independently for the W and 5H colors. Marketplace first-run setup uses native macOS choices; terminal installation also supports custom six-digit hex values. The result is stored in `~/.local/share/codex-pet-energy-bars/config/colors.json`.

`EnergyColorConfiguration` validates and normalizes both colors before the overlay uses them. Each configured color is shared by its label and fill, so W always matches the weekly bar and 5H always matches the five-hour bar. Invalid or missing configuration falls back to the original purple/orange palette.

## Frame-by-frame position tracking

Codex persists pet visibility and anchor geometry in `~/.codex/.codex-global-state.json`. The companion also finds the live Codex pet window so dragging does not wait for a delayed persisted-state write.

While the pet is visible, the overlay samples the live position at 60 FPS. Electron top-left coordinates are converted to AppKit bottom-left coordinates, and every horizontal or vertical pet delta is applied one-for-one to the overlay frame. The bar window therefore moves with the pet throughout a drag rather than jumping to the final position afterward.

## Rendering

The companion window is borderless, non-activating, transparent, shadow-free, and ignores mouse input. The bottom of the window aligns with the pet; only the small area above the pet is used for the two bars. No mood layer, veil, background, or pet shadow is drawn.

## Pet independence

The released plugin tree contains no spritesheets, pet manifests, mascot images, animation previews, or pet-specific installer paths. A fresh installation does not write under `~/.codex/pets` and does not change `selected-avatar-id`.

The runtime retains compatibility with optional energy packs already present in a user's private `~/.local/share/codex-pet-energy-bars/energy-packs` directory. The generic installer neither adds nor removes those private packs, so an existing personal setup can remain functional without distributing its pet assets through GitHub.

## Distribution

The repository is both a Swift package and a Codex plugin marketplace. The plugin bundles the runtime source, color configurator, management skill, and trusted `SessionStart` hook. A version marker lets the hook rebuild the native companion when a new plugin cachebuster is installed.
