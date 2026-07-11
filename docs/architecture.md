# Architecture

Codex Pet Energy Bars is an external, pet-agnostic companion. The public plugin never installs a pet or modifies the Codex application bundle.

```text
Codex app-server ── account/rateLimits/read ──► authoritative quota model
                                                           │
saved W/5H colors ─────────────────────────────────────────┤
local token_count metadata ── widget-compatible sum ──────┤
                                                           ▼
Codex global state + live pet window ─────────► transparent AppKit overlay
                                                  W bar + 5H bar
                                             Today + 5H reset time
                                                  60 FPS tracking
                                                           │
                                                           ▼
                                               user's existing pet
                                                (never bundled)
```

## Quota source

The companion starts one long-lived local `codex app-server`, completes its initialization handshake once, and reuses that session for `account/rateLimits/read`. It accepts only the root `rateLimits` snapshot rendered by Codex Settings. The shorter window is assigned to 5H and the longer window to W.

Quota refreshes every 60 seconds, matching Codex Settings. Requests never overlap and transient failures retry once on the existing session. Within one reset window, used quota may only increase. A changed reset window must appear in three consecutive reads before replacing the accepted snapshot, which filters intermittent reset responses. After two missed refresh cycles, the displayed values change to `—` instead of presenting stale data.

The 5H footer time is formatted directly from the accepted short window's `resetsAt` value in the user's local time zone.

## Daily token source

Codex does not expose an account-wide daily token total through the rate-limit snapshot. `DailyTokenUsageReader` therefore scans only `token_count` events in active and archived local Codex session JSONL files. It never inspects conversation bodies. Its calculation deliberately matches the installed CodexQuota desktop widget: add `last_token_usage.total_tokens`, then deduplicate events by rounded timestamp, per-request total, cumulative total, and limit ID.

Only events from local 00:00 through the exact read time are included. The initial scan is limited to rollout files modified today; any file that receives a new event becomes eligible automatically. Later 60-second refreshes read only appended bytes, so large active sessions are not repeatedly reparsed. The resulting Today value covers this Mac only; activity on another machine is outside its scope.

## User-selected colors

The first GitHub installation asks independently for the W and 5H colors. Marketplace first-run setup uses native macOS choices; terminal installation also supports custom six-digit hex values. The result is stored in `~/.local/share/codex-pet-energy-bars/config/colors.json`.

`EnergyColorConfiguration` validates and normalizes both colors before the overlay uses them. W, its bar, and Today share the weekly color. 5H, its bar, and the 5H reset time share the five-hour color. Invalid or missing configuration falls back to the original purple/orange palette.

## Frame-by-frame position tracking

Codex persists pet visibility and anchor geometry in `~/.codex/.codex-global-state.json`. The companion also finds the live Codex pet window so dragging does not wait for a delayed persisted-state write.

While the pet is visible, the overlay samples the live position at 60 FPS. Electron top-left coordinates are converted to AppKit bottom-left coordinates, and every horizontal or vertical pet delta is applied one-for-one to the overlay frame. The bar window therefore moves with the pet throughout a drag rather than jumping to the final position afterward.

## Rendering

The companion window is borderless, non-activating, transparent, shadow-free, and ignores mouse input. Its geometry reserves a small area above the pet for the two bars and a compact strip below the feet for Today and the 5H reset time. The pet's own rectangle stays exactly aligned with the native pet window. No mood layer, veil, background, or pet shadow is drawn.

## Pet independence

The released plugin tree contains no spritesheets, pet manifests, mascot images, animation previews, or pet-specific installer paths. A fresh installation does not write under `~/.codex/pets` and does not change `selected-avatar-id`.

The runtime retains compatibility with optional energy packs already present in a user's private `~/.local/share/codex-pet-energy-bars/energy-packs` directory. The generic installer neither adds nor removes those private packs, so an existing personal setup can remain functional without distributing its pet assets through GitHub.

Private packs now use three visibly distinct 5H bands: `70-100` lively, `30-69` drowsy, and `0-29` sleepy. The runtime still recognizes older five-level packs and maps the new high, middle, and low states to levels 5, 3, and 1 respectively. Asset changes keep the same stable pet ID, so Codex Settings contains one pet rather than one entry per mood.

## Distribution

The repository is both a Swift package and a Codex plugin marketplace. The plugin bundles the runtime source, color configurator, management skill, and trusted `SessionStart` hook. A version marker lets the hook rebuild the native companion when a new plugin cachebuster is installed.
