# Architecture

Codex Pet Energy Bars deliberately avoids modifying the Codex desktop bundle. It manages one backed-up custom pet spritesheet through an external companion.

```text
Codex app-server ── account/rateLimits/read ──► Quota model
                                                     │
Codex global state ── pet anchor + visibility ───────┤
                                                     ▼
                                    transparent AppKit companion
                                           W bar + 5H bar
                                                     │
                                                     ▼
                                      five-level pet energy pack
                                  stable pet ID + atomic atlas swap
                                           + renderer reload
```

## Quota source

The companion starts one long-lived local `codex app-server`, completes its initialization handshake once, then reuses that session for `account/rateLimits/read`. It accepts only the root `rateLimits` snapshot rendered by Codex Settings and rejects named or keyed model buckets. The shorter window is assigned to 5H and the longer window to W, avoiding a brittle dependency on primary/secondary naming.

Quota is refreshed every 60 seconds, matching Codex Settings. Requests never overlap and transient failures are retried once on the existing session. Within one reset window, used quota may only increase. A changed reset window must appear in three consecutive reads before it can replace the accepted snapshot; this filters the intermittent 2/0 response that otherwise appears as 98/100. The long-lived child is restarted only when its connection fails and is fully reaped on restart or exit. A short failure leaves the latest valid snapshot visible; after two missed refresh cycles without authoritative data, the values change to `—` instead of presenting stale percentages indefinitely.

## Position source

Codex persists the open state and pet anchor in `~/.codex/.codex-global-state.json`. The companion checks that state at 30 Hz while visible, converts Electron top-left coordinates to AppKit bottom-left coordinates, then aligns its transparent window with the pet so dragging remains visually attached.

## Rendering

The companion window is borderless, non-activating, always above normal windows, and ignores mouse input. The bottom of the window aligns with the pet; its extra height grows upward to make room for the two bars. It draws no mood glyph, pet veil, or shadow.

## Single-pet energy collections

An energy collection maps levels 1–5 to five complete Codex v2 atlases under one stable pet ID. Every atlas preserves all standard rows and look directions while replacing the default six-frame loop with a level-specific body animation. Before managing an existing custom pet, the installer backs up its original directory outside the Pet Settings scan path.

When the accepted 5H snapshot crosses a threshold, the manager atomically copies the matching atlas into the one stable pet directory. `selected-avatar-id` remains `custom:xiaoling`. Codex currently caches custom pet assets in a dedicated avatar renderer, so the companion terminates only that renderer process; the Codex main process recreates it immediately with the new animation. Threshold changes are infrequent, and no task or main window is restarted.

Schema 2 manifests also record the five old variant IDs. During upgrade, the companion maps the currently selected legacy variant to the same visual level on the stable ID, then removes the obsolete variant directories. This leaves exactly one Xiaoling entry in Pet Settings without losing the visible state.

## Distribution

The repository is both a Swift package and a Codex plugin marketplace. The Codex plugin contributes a management skill, a trusted `SessionStart` hook, the complete runtime source, and bundled energy collections. Keeping everything inside the plugin makes cached GitHub Marketplace installs self-contained. The runtime installer builds the native executable, installs one stable pet per collection, creates a user LaunchAgent, and starts the companion.
