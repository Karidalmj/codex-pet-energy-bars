# Architecture

Codex Pet Energy Bars deliberately avoids modifying the Codex desktop bundle or a pet spritesheet.

```text
Codex app-server ── account/rateLimits/read ──► Quota model
                                                     │
Codex global state ── pet anchor + visibility ───────┤
                                                     ▼
                                    transparent AppKit companion
                                      W bar + 5H bar + mood veil
```

## Quota source

The companion starts the locally installed `codex app-server`, completes its initialization handshake, then calls `account/rateLimits/read`. The shorter window is assigned to 5H and the longer window to W, avoiding a brittle dependency on primary/secondary naming.

Quota is refreshed every ten seconds. Requests never overlap, and a response with an older reset window cannot replace a newer snapshot. Failure leaves the latest valid snapshot visible and writes a diagnostic message to the companion log.

## Position source

Codex persists the open state and pet anchor in `~/.codex/.codex-global-state.json`. The companion checks that state at 30 Hz while visible, converts Electron top-left coordinates to AppKit bottom-left coordinates, then aligns its transparent window with the pet so dragging remains visually attached.

## Rendering

The companion window is borderless, non-activating, always above normal windows, and ignores mouse input. The bottom of the window aligns with the pet; its extra height grows upward to make room for the two bars. Sleep glyphs provide five universal moods without drawing a rectangular veil or shadow behind the pet.

## Distribution

The repository is both a Swift package and a Codex plugin marketplace. The Codex plugin contributes a management skill, a trusted `SessionStart` hook, and the complete runtime source. Keeping the runtime inside the plugin makes cached GitHub Marketplace installs self-contained. The runtime installer builds the native executable, creates a user LaunchAgent, and starts the companion.
