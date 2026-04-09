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

### Animation Categories

The 43 sprite sheet animations are grouped by purpose:

| Category | Animations | Used for |
|----------|-----------|----------|
| **Processing** | Thinking, Processing, GetTechy, GetArtsy, Save, Print, Writing | bash, edit, write, agent, skill, notebook |
| **Search** | Searching, CheckingSomething, Explain | read, glob, grep, websearch, webfetch, lsp, task |
| **Idle** | Idle1_1, IdleEyeBrowRaise, IdleFingerTap, IdleHeadScratch, Look* (8 directions), Explain | Random idle cycling between events |
| **Snooze** | IdleSnooze, IdleRopePile | After 5+ idle cycles, Clippy falls asleep |
| **Attention** | Wave, GetAttention (wide eyes) | Notifications, task completion |
| **Completion** | Congratulate (checkmark), GetAttention | stop_end_turn, stop_default |
| **Communication** | SendMail, Hearing_1 | user_prompt, mail, tty_typing, ask |
| **Lifecycle** | Greeting (spawn), GoodBye (despawn) | App launch and quit |
| **Cleanup** | EmptyTrash | delete operations |
| **Gestures** | GestureUp/Down/Left/Right | Reserved for future use |
| **Unused** | Hide, Show, IdleAtom, IdleSideToSide, RestPose, Alert (mislabeled — actually headphones, same as Hearing_1), GetWizardy | Not mapped, available in menu |

### Transition Styles

- `.cut` — hard interrupt, clears queue (urgent: errors, quit)
- `.blend` — cross-fade, skips if same animation already playing (default)
- `.queue` — waits for current animation to finish, then blends (gentle: post_tool)

Pre-tool events loop until a post_tool/stop event calls `stopLooping()`.

### Typing Detection

The keyboard listener uses burst detection: only triggers after 5+ keystrokes within 1 second. This avoids reacting to single Enter presses. A debounce interval (default 3s) prevents rapid re-triggering.
