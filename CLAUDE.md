# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Build & Run

```bash
swift build                              # Debug build
swift build -c release                   # Release build
.build/debug/ClippyClaude                # Run debug binary
.build/release/ClippyClaude              # Run release binary
```

No external dependencies — uses only Apple frameworks (AppKit, Network, QuartzCore, Security). Requires macOS 13+ and Swift 5.9+.

No test target exists.

## Hook Installation

```bash
node install-hooks.mjs                   # Installs hooks into ~/.claude/settings.json
```

## Architecture

The app is a macOS menu bar companion that receives Claude Code hook events over HTTP and plays Clippy animations in response.

**Data flow:**
```
Claude Code hook → hook.sh (stdin JSON) → HTTP POST 127.0.0.1:7483/event → Swift app → animation
```

### Key Components

- **main.swift** — AppDelegate, event routing, tool-name-to-animation mapping. The `handlePreTool()` method maps ~20 tool name patterns to specific animations and speech bubbles. Also sets up the menu bar status item with manual animation triggers.
- **AnimationEngine.swift** — Loads `agent.json` (frame metadata for 43 animations) and `map.png` (sprite sheet, 124×93px frames). Drives frame playback with timers, handles probabilistic branching between frames, and manages idle cycling (falls asleep after 5+ idle cycles). Three transition styles: `.cut` (interrupt), `.blend` (crossfade), `.queue` (wait then play).
- **HttpServer.swift** — NWListener on port 7483. Minimal HTTP parser. Routes: `GET /health`, `POST /event`. Validates `X-Clippy-Token` header.
- **ClippyWindow.swift** — Borderless always-on-top 200×250 floating window. Hosts the sprite view (1.5× scaled) and speech bubble. Single-click → Wave, double-click → focus terminal, drag to reposition.
- **SpeechBubbleView.swift** — Yellow speech bubble with triangle pointer, auto-sized to text, hides after 4s.
- **AuthToken.swift** — Generates 256-bit random token to `~/.claude/clippy-token` (mode 0600), cleaned up on exit.
- **TerminalFocus.swift** — Generates AppleScript to focus the terminal running Claude Code. iTerm2 and Terminal.app get tty-based session matching; others get generic activation.
- **hook.sh** — Reads hook JSON from stdin, captures tty/terminal info, POSTs to the app. Uses Python3 for safe JSON transformation.

### Event Types

The `ClaudeEvent` struct (in HttpServer.swift) accepts these types: `pre_tool`, `post_tool`, `stop`, `notification`, `user_prompt`, `animation`. The `type` field drives dispatch in `AppDelegate.handleEvent()`.
