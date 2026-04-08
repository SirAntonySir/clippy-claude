#!/bin/bash
# Clippy-Claude hook script
# Called by Claude Code hooks. Reads JSON from stdin, forwards to the Clippy app.
# Optimized for minimal latency — no python3, no external JSON parsers.

INPUT=$(cat)
HOOK_TYPE="${CLIPPY_HOOK_TYPE:-unknown}"

# Read auth token
TOKEN_FILE="$HOME/.claude/clippy-token"
AUTH_TOKEN=""
if [ -f "$TOKEN_FILE" ]; then
  AUTH_TOKEN=$(<"$TOKEN_FILE")
fi

# Capture terminal info for focus-on-click
TTY_PATH=$(tty 2>/dev/null || echo "")
TERM_APP="${TERM_PROGRAM:-}"

# Extract a JSON string field using pure bash (no external commands).
# Usage: extract_field "$INPUT" "field_name"
extract_field() {
  local rest="${1#*\"${2}\":\"}"
  [ "$rest" = "$1" ] && return
  printf '%s' "${rest%%\"*}"
}

# Build event JSON based on hook type
case "$HOOK_TYPE" in
  PreToolUse)
    TOOL=$(extract_field "$INPUT" "tool_name")
    JSON="{\"type\":\"pre_tool\",\"tool\":\"$TOOL\",\"tty\":\"$TTY_PATH\",\"termApp\":\"$TERM_APP\"}"
    ;;
  PostToolUse)
    TOOL=$(extract_field "$INPUT" "tool_name")
    JSON="{\"type\":\"post_tool\",\"tool\":\"$TOOL\",\"tty\":\"$TTY_PATH\",\"termApp\":\"$TERM_APP\"}"
    ;;
  Stop)
    REASON=$(extract_field "$INPUT" "stop_reason")
    JSON="{\"type\":\"stop\",\"reason\":\"$REASON\",\"tty\":\"$TTY_PATH\",\"termApp\":\"$TERM_APP\"}"
    ;;
  Notification)
    MSG=$(extract_field "$INPUT" "message")
    JSON="{\"type\":\"notification\",\"message\":\"$MSG\",\"tty\":\"$TTY_PATH\",\"termApp\":\"$TERM_APP\"}"
    ;;
  UserPromptSubmit)
    JSON="{\"type\":\"user_prompt\",\"tty\":\"$TTY_PATH\",\"termApp\":\"$TERM_APP\"}"
    ;;
  *)
    JSON="{\"type\":\"$HOOK_TYPE\",\"tty\":\"$TTY_PATH\",\"termApp\":\"$TERM_APP\"}"
    ;;
esac

# Synchronous send with tight timeouts — backgrounding doesn't work
# because Claude Code kills the process group when the hook exits.
# Localhost round-trip is ~5ms so this doesn't slow things down.
curl -s -X POST http://127.0.0.1:7483/event \
  -H "Content-Type: application/json" \
  -H "X-Clippy-Token: $AUTH_TOKEN" \
  -d "$JSON" \
  --connect-timeout 0.1 \
  --max-time 0.3 \
  < /dev/null > /dev/null 2>&1

exit 0
