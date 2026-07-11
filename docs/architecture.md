# Architecture

Codex Pet Energy Bars deliberately avoids modifying the Codex desktop bundle or a pet spritesheet.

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
                                  selected pet variant + renderer reload
```

## Quota source

The companion starts the locally installed `codex app-server`, completes its initialization handshake, then calls `account/rateLimits/read`. If Codex returns multiple independently metered buckets, the companion explicitly selects `rateLimitsByLimitId.codex`, the same main bucket displayed in Codex Settings, instead of the compatibility bucket that can represent another model. The shorter window is assigned to 5H and the longer window to W, avoiding a brittle dependency on primary/secondary naming.

Quota is refreshed every ten seconds. Requests never overlap, transient failures are retried once, and every successful main-bucket response replaces the previous snapshot. Model-specific compatibility responses are rejected rather than displayed. The app-server handshake is completed for every read and the child process is fully reaped afterward. A short failure leaves the latest valid snapshot visible; after 30 seconds without authoritative data, the values change to `—` instead of presenting stale percentages as current.

## Position source

Codex persists the open state and pet anchor in `~/.codex/.codex-global-state.json`. The companion checks that state at 30 Hz while visible, converts Electron top-left coordinates to AppKit bottom-left coordinates, then aligns its transparent window with the pet so dragging remains visually attached.

## Rendering

The companion window is borderless, non-activating, always above normal windows, and ignores mouse input. The bottom of the window aligns with the pet; its extra height grows upward to make room for the two bars. It draws no mood glyph, pet veil, or shadow.

## Animated energy packs

An energy pack maps levels 1–5 to five complete Codex v2 pet variants. Each variant preserves all standard rows and look directions while replacing the default six-frame loop with a level-specific body animation. The original pet directory is never overwritten.

When the accepted 5H snapshot crosses a threshold, the manager updates `selected-avatar-id` to the matching installed variant. Codex currently caches custom pet assets in a dedicated avatar renderer, so the companion terminates only that renderer process; the Codex main process recreates it immediately with the selected animation. Threshold changes are infrequent, and no task or main window is restarted.

## Distribution

The repository is both a Swift package and a Codex plugin marketplace. The Codex plugin contributes a management skill, a trusted `SessionStart` hook, the complete runtime source, and bundled energy packs. Keeping everything inside the plugin makes cached GitHub Marketplace installs self-contained. The runtime installer builds the native executable, installs available pet variants, creates a user LaunchAgent, and starts the companion.
