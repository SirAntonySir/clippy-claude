# Clippy Claude

A native macOS desktop companion that brings back the classic Microsoft Office Assistant — Clippy — and connects him to [Claude Code](https://claude.ai/code). Clippy sits on your desktop, reacts to what Claude is doing in real time, and shows speech bubbles describing each action.

![macOS](https://img.shields.io/badge/macOS-13%2B-blue) ![Swift](https://img.shields.io/badge/Swift-5.9-orange) ![License](https://img.shields.io/badge/license-MIT-green)

<p align="center">
  <img src="assets/screenshot-1.png" width="420" alt="Clippy sitting on the desktop next to Claude Code">
  <img src="assets/screenshot-2.png" width="420" alt="Clippy idle on the desktop while Claude Code runs">
</p>

## What it does

Clippy lives as a floating, always-on-top window in the corner of your screen. Through Claude Code hooks, he receives live events and reacts with context-aware animations:

| Claude Code event | Clippy animations | Speech bubble |
|---|---|---|
| Running a shell command | Processing, GetTechy, Thinking, Save | "Running a command..." |
| Editing code | GetTechy, GetArtsy, Writing | "Editing code..." |
| Reading a file | Searching, CheckingSomething, LookDown | "Reading a file..." |
| Searching code (Grep) | Searching, CheckingSomething, LookLeft/Right | "Searching code..." |
| Spawning a sub-agent | Processing, GetTechy, GetArtsy, Thinking | "Calling for backup..." |
| User sends a prompt | SendMail | "Got it! Let me think..." |
| Task complete | Congratulate, Alert | "Done!" |
| Notification | Wave, Alert | Custom message |
| Sending email (MCP) | SendMail | "Sending a message..." |
| User typing (5+ keys/sec) | Hearing_1, Writing | — |
| Idle for a while | IdleSnooze, IdleRopePile | Falls asleep |

Each tool event picks randomly from its animation pool (avoiding consecutive repeats). Animations loop during tool execution and stop when the tool finishes.

When idle, Clippy cycles through random idle animations (Look directions, finger tapping, head scratching, etc.), occasionally offers unsolicited advice ("It looks like you're coding. Need help?"), and eventually falls asleep if Claude goes quiet for 5+ idle cycles.

**Double-click** Clippy to jump straight to the terminal session running Claude Code (supports iTerm2, Terminal.app, and other terminals). **Drag** him anywhere on screen. Access animations manually from the **menu bar icon** (paperclip).

## Installation

### Prerequisites

- macOS 13 (Ventura) or later
- [Swift 5.9+](https://www.swift.org/install/) (included with Xcode or Xcode Command Line Tools)
- [Claude Code](https://claude.ai/code) installed and working

### Build and install

```bash
# Clone the repo
git clone https://github.com/SirAntonySir/clippy-claude.git
cd clippy-claude

# Build the release binary
swift build -c release

# Create the .app bundle in ~/Applications
mkdir -p ~/Applications/ClippyClaude.app/Contents/{MacOS,Resources}
cp .build/release/ClippyClaude ~/Applications/ClippyClaude.app/Contents/MacOS/
cp .build/release/ClippyClaude_ClippyClaude.bundle ~/Applications/ClippyClaude.app/Contents/Resources/

cat > ~/Applications/ClippyClaude.app/Contents/Info.plist << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>
    <string>ClippyClaude</string>
    <key>CFBundleIdentifier</key>
    <string>com.clippy-claude</string>
    <key>CFBundleVersion</key>
    <string>1.0</string>
    <key>CFBundleExecutable</key>
    <string>ClippyClaude</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
EOF
```

Or simply run it directly from the terminal:

```bash
swift build && .build/debug/ClippyClaude
```

### Install the Claude Code hooks

The hooks are what connect Claude Code to Clippy. Run the installer:

```bash
node install-hooks.mjs
```

This adds entries to `~/.claude/settings.json` for the following hook types:
- **PreToolUse** — triggers animations when Claude starts using a tool
- **PostToolUse** — returns to idle after a tool finishes
- **Stop** — reacts to completion, token limits, etc.
- **Notification** — "needs your attention" alerts
- **UserPromptSubmit** — greets you when you send a message

### Launch at login (optional)

Go to **System Settings > General > Login Items** and add `ClippyClaude` from `~/Applications`.

## How it works

```
Claude Code  ──hook.sh──>  HTTP POST :7483  ──>  ClippyClaude.app
  (hooks)       (stdin)      /event               (animations)
```

1. Claude Code fires hook events (tool use, stop, notification, etc.)
2. `hook.sh` reads the JSON from stdin, enriches it with terminal info (tty path, terminal app), and sends it as an HTTP POST to `127.0.0.1:7483`
3. The Swift app's built-in HTTP server receives the event, authenticates it via a shared token (`~/.claude/clippy-token`), and dispatches the appropriate animation
4. Animations are rendered from a classic Clippy sprite sheet (`map.png`) with frame data defined in `agent.json`

### Security

Communication between the hook and the app is authenticated with a random 256-bit token generated on each launch and written to `~/.claude/clippy-token` (mode `0600`). The token is passed via the `X-Clippy-Token` header and cleaned up on exit.

### Project structure

```
├── Package.swift                     # SPM package definition
├── Sources/ClippyClaude/
│   ├── main.swift                    # App entry point, event → animation mapping
│   ├── AnimationEngine.swift         # Sprite sheet player with transition styles (cut/blend/queue)
│   ├── ClippyWindow.swift            # Floating borderless window, drag + double-click
│   ├── SpeechBubbleView.swift        # Classic yellow speech bubble with triangle pointer
│   ├── HttpServer.swift              # Lightweight NWListener-based HTTP server on :7483
│   ├── AuthToken.swift               # Shared secret generation and cleanup
│   ├── TerminalFocus.swift           # AppleScript-based terminal focus (iTerm2, Terminal.app)
│   ├── ToolMappingConfig.swift       # Default animation↔tool mappings and settings persistence
│   ├── SettingsWindow.swift          # GUI for customizing animation pools and speech text
│   ├── KeyboardListener.swift        # Global keyboard monitor with burst detection
│   └── Resources/
│       ├── agent.json                # Animation frame data (coordinates, durations, branching)
│       └── map.png                   # Clippy sprite sheet
├── hook.sh                           # Shell hook script called by Claude Code
└── install-hooks.mjs                 # Installs hooks into ~/.claude/settings.json
```

## Credits & Inspiration

- **[clippy](https://github.com/pithings/clippy)** by pithings — the Clippy sprite sheet and animation data (`agent.json`, `map.png`) used in this project originate from this repository.
- **[clippy](https://github.com/felixrieseberg/clippy)** by Felix Rieseberg — a standalone Electron desktop app that brings Clippy back as an AI chat assistant. Served as inspiration for building a native macOS companion.
- **[clippy-js](https://www.smore.com/clippy-js)** by Smore — the original JavaScript revival of Microsoft's Office Assistants that made Clippy available to the web.
- **[terminal-clippy](https://github.com/SirAntonySir/terminal-clippy)** — my earlier Node.js experiment rendering Clippy animations directly in the terminal using half-block characters. That project proved the concept and informed the animation engine design.
- **Microsoft Office Assistant (Clippit)** — the original 1997 paperclip that started it all. Love him or hate him, he's iconic.
- **[Claude Code](https://claude.ai/code)** by Anthropic — the AI coding assistant whose hooks system makes this integration possible.

## License

MIT
