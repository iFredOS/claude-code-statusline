#!/bin/bash
# install-statusline.sh — Claude Code statusline installer for macOS / Linux
# Usage: bash install-statusline.sh

set -e

CLAUDE_DIR="$HOME/.claude"
STATUSLINE="$CLAUDE_DIR/statusline.sh"
SETTINGS="$CLAUDE_DIR/settings.json"

# --- Prerequisites ---
echo "Checking prerequisites..."

if ! command -v jq &>/dev/null; then
  echo "ERROR: jq not found."
  if command -v brew &>/dev/null; then
    echo "  Install with: brew install jq"
  else
    echo "  Install with your package manager (apt install jq, etc.)"
  fi
  exit 1
fi

if ! command -v python3 &>/dev/null; then
  echo "ERROR: python3 not found. Install Python 3 first."
  exit 1
fi

echo "  jq: $(jq --version)"
echo "  python3: $(python3 --version)"

# --- Create ~/.claude if needed ---
mkdir -p "$CLAUDE_DIR"

# --- Copy statusline.sh ---
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
echo "Writing $STATUSLINE ..."
cp "$SCRIPT_DIR/statusline.sh" "$STATUSLINE"
chmod +x "$STATUSLINE"
echo "  Written and made executable."

# --- Update ~/.claude/settings.json ---
echo "Updating $SETTINGS ..."
[ -f "$SETTINGS" ] || echo '{}' > "$SETTINGS"

TMP=$(mktemp)
jq --arg cmd "bash $HOME/.claude/statusline.sh" \
  '.statusLine = {"type":"command","command":$cmd,"padding":0}' \
  "$SETTINGS" > "$TMP" && mv "$TMP" "$SETTINGS"

echo "  statusLine.command set to: bash $HOME/.claude/statusline.sh"

echo ""
echo "Done! Restart Claude Code to activate the statusline."
echo ""
echo "Requires: jq (installed), python3 (installed)"
echo "Optional: curl (for live CAD rate — falls back to 1.38 if unavailable)"
