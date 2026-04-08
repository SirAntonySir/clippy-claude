#!/bin/bash
# Clippy-Claude hook script
# Called by Claude Code hooks. Reads JSON from stdin, forwards to the Clippy Electron app.
# Environment variable CLIPPY_HOOK_TYPE is set by the hook configuration.

INPUT=$(cat)
HOOK_TYPE="${CLIPPY_HOOK_TYPE:-unknown}"

# Read auth token
TOKEN_FILE="$HOME/.claude/clippy-token"
AUTH_TOKEN=""
if [ -f "$TOKEN_FILE" ]; then
  AUTH_TOKEN=$(cat "$TOKEN_FILE")
fi

# Capture terminal info for focus-on-click
TTY_PATH=$(tty 2>/dev/null || echo "")
TERM_APP="${TERM_PROGRAM:-}"

# Build JSON safely using python3 — values passed as arguments to avoid injection
JSON=$(python3 -c '
import sys, json

try:
    input_data = json.loads(sys.argv[1]) if sys.argv[1] else {}
except (json.JSONDecodeError, IndexError):
    input_data = {}

hook_type = sys.argv[2]
tty_path = sys.argv[3]
term_app = sys.argv[4]

event = {"tty": tty_path, "termApp": term_app}

if hook_type == "PreToolUse":
    event["type"] = "pre_tool"
    event["tool"] = input_data.get("tool_name", "")
elif hook_type == "PostToolUse":
    event["type"] = "post_tool"
    event["tool"] = input_data.get("tool_name", "")
elif hook_type == "Stop":
    event["type"] = "stop"
    event["reason"] = input_data.get("stop_reason", "")
elif hook_type == "Notification":
    event["type"] = "notification"
    event["message"] = input_data.get("message", "")
elif hook_type == "UserPromptSubmit":
    event["type"] = "user_prompt"
else:
    event["type"] = hook_type

print(json.dumps(event))
' "$INPUT" "$HOOK_TYPE" "$TTY_PATH" "$TERM_APP" 2>/dev/null)

# Fallback if python3 failed
if [ -z "$JSON" ]; then
  exit 0
fi

# Fire and forget — don't slow down Claude Code
curl -s -X POST http://127.0.0.1:7483/event \
  -H "Content-Type: application/json" \
  -H "X-Clippy-Token: $AUTH_TOKEN" \
  -d "$JSON" \
  --connect-timeout 0.5 \
  --max-time 1 \
  > /dev/null 2>&1 &

exit 0
