# Architecture

Codex Pet Energy Bars is an external, pet-agnostic companion. The public plugin never installs a pet or modifies the Codex application bundle.

```text
Codex app-server ── account/rateLimits/read ──► authoritative quota model
                                                           │
saved W/Today colors ──────────────────────────────────────┤
local token_count metadata ── widget-compatible sum ──────┤
                                                           ▼
Codex global state + live pet window ─────────► transparent AppKit overlay
                                             W bar + Today token value
                                                  60 FPS tracking
                                                           │
                                                           ▼
                                               user's existing pet
                                                (never bundled)
```

## Quota source

The companion starts one long-lived local `codex app-server`, completes its initialization handshake once, and reuses that session for `account/rateLimits/read`. It accepts only the root `rateLimits` snapshot rendered by Codex Settings. The current API returns one 10,080-minute window; that window is assigned to W. For compatibility with older responses that still contain two windows, the longer window is retained and the shorter one is ignored.

Quota refreshes every 60 seconds, matching Codex Settings. Requests never overlap and transient failures retry once on the existing session. Within one weekly reset window, used quota may only increase. A changed reset window must appear in three consecutive reads before replacing the accepted snapshot, which filters intermittent reset responses. After two missed refresh cycles, the displayed value changes to `—` instead of presenting stale data.

## Daily token source

Codex does not expose an account-wide daily token total through the rate-limit snapshot. `DailyTokenUsageReader` therefore scans only `token_count` events in active and archived local Codex session JSONL files. It never inspects conversation bodies. Its calculation deliberately matches the installed CodexQuota desktop widget: add `last_token_usage.total_tokens`, then deduplicate events by rounded timestamp, per-request total, cumulative total, and limit ID.

Only events from local 00:00 through the exact read time are included. The initial scan is limited to rollout files modified today; any file that receives a new event becomes eligible automatically. Later 60-second refreshes read only appended bytes, so large active sessions are not repeatedly reparsed. The resulting Today value covers this Mac only; activity on another machine is outside its scope.

## User-selected colors

The first GitHub installation asks independently for the W and Today colors. Marketplace first-run setup uses native macOS choices; terminal installation also supports custom six-digit hex values. The result is stored in `~/.local/share/codex-pet-energy-bars/config/colors.json`.

`EnergyColorConfiguration` validates and normalizes both colors before the overlay uses them. W and its bar use the weekly color; Today and its value use the Today color. Schema-one color files are migrated by treating their former five-hour color as the Today color. Invalid or missing configuration falls back to the original purple/orange palette.

## Frame-by-frame position tracking

Codex persists pet visibility and placement in `~/.codex/.codex-global-state.json`. Older builds stored the complete window, anchor, and mascot geometry. Current builds store only the mascot's top-left position and display bounds. The companion supports both schemas.

For the current schema, the live native mascot-effect window and draggable pet root share a center. Their measured padding recovers the exact mascot rectangle, including its width and height, without guessing from a particular pet. For the legacy schema, the live anchor is still derived from the window origin plus the mascot's stable in-window offset. In both cases, dragging does not wait for a delayed persisted-state write.

While the pet is visible, the overlay samples the live position at 60 FPS. Electron top-left coordinates are converted to AppKit bottom-left coordinates, and every horizontal or vertical pet delta is applied one-for-one to the overlay frame. The bar window therefore moves with the pet throughout a drag rather than jumping to the final position afterward.

## Rendering

The companion window is borderless, non-activating, transparent, shadow-free, and ignores mouse input. Its geometry reserves one compact row above the pet: the W bar occupies the left column and Today occupies the right column. Nothing is drawn below the feet. The pet's own rectangle stays exactly aligned with the native pet window. No mood layer, veil, background, or pet shadow is drawn.

Current Codex builds can create a separate native mascot-fog layer behind the pet. The companion persists Codex's own `avatar-overlay-force-non-native-rendering` fallback preference, which removes that fog after the desktop app is restarted once. The original preference is recorded for uninstall. This does not edit the Codex app bundle, hide the mascot, or change unrelated windows.

## Pet independence

The released plugin tree contains no spritesheets, pet manifests, mascot images, animation previews, or pet-specific installer paths. A fresh installation does not write under `~/.codex/pets` and does not change `selected-avatar-id`.

The runtime retains compatibility with optional energy packs already present in a user's private `~/.local/share/codex-pet-energy-bars/energy-packs` directory. The generic installer neither adds nor removes those private packs, so an existing personal setup can remain functional without distributing its pet assets through GitHub.

Private packs use three visibly distinct weekly-energy bands: `70-100` lively, `30-69` drowsy, and `0-29` sleepy. The runtime still recognizes older five-level packs and maps the new high, middle, and low states to levels 5, 3, and 1 respectively. Asset changes keep the same stable pet ID, so Codex Settings contains one pet rather than one entry per mood.

## Distribution

The repository is both a Swift package and a Codex plugin marketplace. The plugin bundles the runtime source, color configurator, management skill, and trusted `SessionStart` hook. A version marker lets the hook rebuild the native companion when a new plugin cachebuster is installed.
