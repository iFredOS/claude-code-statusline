#!/bin/bash
VERSION="1.3.0"
input=$(cat)

# ── State file (throttle + persistent metrics) ────────────────────────────────
STATE="$HOME/.claude/.cc-hud-state"
NOW_S=$(date +%s)
LAST_RENDER=0; PEAK_CTX=0; LAST_SID=""
LAST_TOOL_USES=0; LAST_TOOL_ERRORS=0; LAST_CACHE_PCT=0
LAST_COMPACT=0; LAST_MCP_CALLS=0; LAST_MCP_SERVERS=0; LAST_AGENT_SPAWNS=0
if [ -f "$STATE" ]; then
  while IFS='=' read -r k v; do
    case "$k" in
      last_render)   LAST_RENDER="$v" ;;
      peak_ctx)      PEAK_CTX="$v" ;;
      last_sid)      LAST_SID="$v" ;;
      t_uses)        LAST_TOOL_USES="$v" ;;
      t_errors)      LAST_TOOL_ERRORS="$v" ;;
      cache_pct)     LAST_CACHE_PCT="$v" ;;
      compact)       LAST_COMPACT="$v" ;;
      mcp_calls)     LAST_MCP_CALLS="$v" ;;
      mcp_servers)   LAST_MCP_SERVERS="$v" ;;
      agent_spawns)  LAST_AGENT_SPAWNS="$v" ;;
    esac
  done < "$STATE"
fi
ELAPSED=$(( NOW_S - LAST_RENDER ))
# Skip expensive JSONL scan if rendered <2s ago; reuse cached stats
SKIP_JSONL=0
[ "$ELAPSED" -lt 2 ] && SKIP_JSONL=1

# ── JSON parse ───────────────────────────────────────────────────────────────
# transcript_path extracted separately — Windows backslashes in @tsv get doubled,
# which shifts all subsequent numeric fields and breaks seven_day parsing.
TRANSCRIPT_PATH=$(printf '%s' "$input" | jq -r '.transcript_path // ""')
IFS=$'\t' read -r MODEL CURRENT_DIR COST CTX_PCT CTX_TOKENS CTX_SIZE \
                   ADDED REMOVED WALL_MS SESSION_ID \
                   FIVE_HR_PCT FIVE_HR_RESETS SEVEN_DAY_PCT < <(
  printf '%s' "$input" | jq -r '[
    .model.display_name // "Unknown",
    .workspace.current_dir // "",
    .cost.total_cost_usd // 0,
    .context_window.used_percentage // 0,
    .context_window.total_input_tokens // 0,
    .context_window.context_window_size // 200000,
    .cost.total_lines_added // 0,
    .cost.total_lines_removed // 0,
    .cost.total_duration_ms // 0,
    .session_id // "",
    (.rate_limits.five_hour.used_percentage // 0),
    (.rate_limits.five_hour.resets_at // 0),
    (.rate_limits.seven_day.used_percentage // 0)
  ] | @tsv' | tr -d '\r'
)

# ── ANSI Colors ───────────────────────────────────────────────────────────────
RESET='\033[0m'; BOLD='\033[1m'; DIM='\033[2m'
RED='\033[31m'; GREEN='\033[32m'; YELLOW='\033[33m'
MAGENTA='\033[35m'; CYAN='\033[36m'; WHITE='\033[37m'
ORANGE='\033[38;5;208m'
SEP="${RESET}  ${DIM}┃${RESET}  "
SEP2="${RESET}  ${DIM}·${RESET}  "

# ── Model tier ────────────────────────────────────────────────────────────────
case "$MODEL" in
  *Opus*)   MODEL_COLOR=$RED;    MODEL_ICON="◆" ;;
  *Sonnet*) MODEL_COLOR=$GREEN;  MODEL_ICON="●" ;;
  *Haiku*)  MODEL_COLOR=$CYAN;   MODEL_ICON="○" ;;
  *)        MODEL_COLOR=$WHITE;  MODEL_ICON="·" ;;
esac

# ── USD → CAD rate (daily cache, fallback 1.38) ───────────────────────────────
RATE_CACHE="$HOME/.claude/usd_cad_rate.cache"
CAD_RATE="1.38"; NEED_FETCH=1
if [ -f "$RATE_CACHE" ]; then
  CACHE_AGE=$(( NOW_S - $(date -r "$RATE_CACHE" +%s 2>/dev/null || echo 0) ))
  if [ "$CACHE_AGE" -lt 86400 ]; then
    CACHED=$(cat "$RATE_CACHE" 2>/dev/null)
    [ -n "$CACHED" ] && CAD_RATE="$CACHED" && NEED_FETCH=0
  fi
fi
if [ "$NEED_FETCH" = "1" ]; then
  FETCHED=$(curl -sf --max-time 3 "https://api.frankfurter.app/latest?from=USD&to=CAD" \
    | jq -r '.rates.CAD // empty' 2>/dev/null)
  [ -n "$FETCHED" ] && { CAD_RATE="$FETCHED"; echo "$CAD_RATE" > "$RATE_CACHE"; }
fi

# ── Cost ──────────────────────────────────────────────────────────────────────
COST_CAD=$(awk "BEGIN {printf \"%.4f\", $COST * $CAD_RATE}")
COST_FMT=$(printf '%.2f' "$COST_CAD")
COST_VAL=$(awk "BEGIN {printf \"%d\", $COST_CAD * 100}")
if   [ "${COST_VAL:-0}" -lt 50  ] 2>/dev/null; then COST_COLOR=$GREEN
elif [ "${COST_VAL:-0}" -lt 200 ] 2>/dev/null; then COST_COLOR=$YELLOW
else                                                  COST_COLOR=$RED; fi

# ── Context % + bar ───────────────────────────────────────────────────────────
CTX_INT=$(printf '%.0f' "$CTX_PCT")
if   [ "$CTX_INT" -lt 50 ]; then CTX_COLOR=$GREEN;  CTX_ICON="▓"
elif [ "$CTX_INT" -lt 75 ]; then CTX_COLOR=$YELLOW; CTX_ICON="▒"
elif [ "$CTX_INT" -lt 90 ]; then CTX_COLOR=$ORANGE; CTX_ICON="░"
else                              CTX_COLOR=$RED;    CTX_ICON="!"; fi
FILLED=$(( CTX_INT / 10 ))
BAR=""
for i in $(seq 1 10); do
  [ $i -le $FILLED ] && BAR="${BAR}█" || BAR="${BAR}░"
done

# ── Peak context (persisted across renders; reset on new session) ─────────────
[ -n "$SESSION_ID" ] && [ "$SESSION_ID" != "$LAST_SID" ] && PEAK_CTX=0
[ "${CTX_INT:-0}" -gt "${PEAK_CTX:-0}" ] 2>/dev/null && PEAK_CTX=$CTX_INT
PEAK_STR=""
PEAK_DIFF=$(( PEAK_CTX - CTX_INT ))
[ "${PEAK_DIFF:-0}" -ge 20 ] 2>/dev/null && \
  PEAK_STR=" ${DIM}pk${PEAK_CTX}%${RESET}"

# ── Compact-time predictor ────────────────────────────────────────────────────
VEL_STR=""
if [ "${WALL_MS:-0}" -gt 0 ] && [ "${CTX_TOKENS:-0}" -gt 0 ]; then
  WALL_MIN=$(awk "BEGIN {printf \"%.4f\", $WALL_MS / 60000}")
  VEL=$(awk "BEGIN {printf \"%d\", $CTX_TOKENS / $WALL_MIN}")
  REMAINING=$(( CTX_SIZE - CTX_TOKENS ))
  if [ -n "$VEL" ] && [ "$VEL" -gt 0 ] 2>/dev/null; then
    MINS=$(awk "BEGIN {printf \"%d\", $REMAINING / $VEL}")
    if [ -n "$MINS" ] && [ "$MINS" -gt 0 ] 2>/dev/null; then
      if [ "$MINS" -ge 60 ]; then
        HRS=$(( MINS / 60 )); REM=$(( MINS % 60 ))
        VEL_STR="${CYAN}⏱  ${HRS}h${REM}m${RESET}"
      else
        VEL_STR="${CYAN}⏱  ${MINS}m${RESET}"
      fi
    fi
  fi
fi

# ── Rate-limit timers (from payload — exact, no JSONL inference) ──────────────
BLOCK_STR=""
if [ "${FIVE_HR_RESETS:-0}" -gt 0 ] 2>/dev/null; then
  BLOCK_LEFT=$(( FIVE_HR_RESETS - NOW_S ))
  if [ "$BLOCK_LEFT" -gt 0 ] 2>/dev/null; then
    BLK_HRS=$(( BLOCK_LEFT / 3600 ))
    BLK_MIN=$(( (BLOCK_LEFT % 3600) / 60 ))
    if   [ "$BLOCK_LEFT" -gt 3600 ]; then BLK_COLOR=$GREEN
    elif [ "$BLOCK_LEFT" -gt 900  ]; then BLK_COLOR=$YELLOW
    else                                   BLK_COLOR=$RED; fi
    BLOCK_STR="${BLK_COLOR}⧗ ${BLK_HRS}h${BLK_MIN}m${RESET}"
    [ "${FIVE_HR_PCT:-0}" -gt 0 ] && \
      BLOCK_STR="${BLOCK_STR} ${DIM}${FIVE_HR_PCT}%${RESET}"
  fi
fi

SEVEN_DAY_STR=""
if [ "${SEVEN_DAY_PCT:-0}" -gt 0 ] 2>/dev/null; then
  if   [ "$SEVEN_DAY_PCT" -ge 80 ]; then SDAY_COLOR=$RED
  elif [ "$SEVEN_DAY_PCT" -ge 50 ]; then SDAY_COLOR=$YELLOW
  else                                    SDAY_COLOR=$GREEN; fi
  SEVEN_DAY_STR="${SDAY_COLOR}📅 ${SEVEN_DAY_PCT}%${RESET}"
fi

# ── Git: branch + dirty indicators + worktree ─────────────────────────────────
GIT_STR=""
GIT_DIRTY_COUNTS=""
if git rev-parse --git-dir > /dev/null 2>&1; then
  BRANCH=$(git branch --show-current 2>/dev/null)
  if [ -n "$BRANCH" ]; then
    STAGED=$(git diff --cached --name-only 2>/dev/null | wc -l | tr -d ' ')
    UNSTAGED=$(git diff --name-only 2>/dev/null | wc -l | tr -d ' ')
    UNTRACKED=$(git ls-files --others --exclude-standard 2>/dev/null | wc -l | tr -d ' ')
    DIRTY=""
    [ "$STAGED"    -gt 0 ] && DIRTY="${DIRTY}${GREEN}✎${STAGED}${RESET}"
    [ "$UNSTAGED"  -gt 0 ] && DIRTY="${DIRTY}${DIRTY:+  }${YELLOW}~${UNSTAGED}${RESET}"
    [ "$UNTRACKED" -gt 0 ] && DIRTY="${DIRTY}${DIRTY:+  }${RED}?${UNTRACKED}${RESET}"
    [ -n "$DIRTY" ] && GIT_DIRTY_COUNTS="  ${DIRTY}"
    GIT_DIR_PATH=$(git rev-parse --git-dir 2>/dev/null)
    WT_STR=""
    if [[ "$GIT_DIR_PATH" == *"worktrees"* ]]; then
      WT_NAME=$(basename "$(git rev-parse --show-toplevel 2>/dev/null)")
      WT_STR=" ${DIM}⑂ ${WT_NAME}${RESET}"
    fi
    GIT_STR="  ⎇ ${CYAN}${BRANCH}${RESET}${GIT_DIRTY_COUNTS}${WT_STR}"
  fi
fi

# ── Lines added/removed (hidden when both zero) ───────────────────────────────
LINES_STR=""
if [ "${ADDED:-0}" -gt 0 ] || [ "${REMOVED:-0}" -gt 0 ] 2>/dev/null; then
  LINES_STR="${SEP2}✏️  ${GREEN}+${ADDED}${RESET}${DIM}/${RESET}${RED}-${REMOVED}${RESET}"
fi

# ── Burn rate ─────────────────────────────────────────────────────────────────
BURN_STR=""
if [ "${WALL_MS:-0}" -gt 0 ]; then
  BURN=$(awk "BEGIN {printf \"%.2f\", $COST_CAD / ($WALL_MS / 3600000)}")
  BURN_STR=" ${DIM}~CA\$${BURN}/hr${RESET}"
fi

# ── JSONL stats (throttled) ───────────────────────────────────────────────────
TOOL_STR=""; CACHE_STR=""; COMPACT_STR=""; SUCCESS=""
MCP_STR=""; AGENT_STR=""
# transcript_path is a Windows path — convert to bash path for file ops
JSONL="$TRANSCRIPT_PATH"
DRIVE_LC=$(printf '%s' "$JSONL" | cut -c1 | tr 'A-Z' 'a-z')
REST=$(printf '%s' "$JSONL" | cut -c3- | sed 's|\\|/|g')
JSONL_BASH="/${DRIVE_LC}${REST}"

if [ "$SKIP_JSONL" = "1" ]; then
  TOOL_USES=$LAST_TOOL_USES; TOOL_ERRORS=$LAST_TOOL_ERRORS
  CACHE_PCT=$LAST_CACHE_PCT; COMPACT_COUNT=$LAST_COMPACT
  MCP_CALLS=$LAST_MCP_CALLS; MCP_SERVERS=$LAST_MCP_SERVERS
  AGENT_SPAWNS=$LAST_AGENT_SPAWNS
elif [ -n "$JSONL_BASH" ] && [ -f "$JSONL_BASH" ]; then
  STATS=$(python3 - "$JSONL" "$NOW_S" 2>/dev/null <<'PYEOF'
import json, sys, time, calendar

jsonl_path = sys.argv[1]
now = int(sys.argv[2])
tool_uses = 0; tool_errors = 0
cache_read = 0; cache_create = 0; inp = 0; compactions = 0
mcp_calls = 0; mcp_servers = set(); agent_spawns = 0

try:
    _f = open(jsonl_path, errors='replace')
except OSError:
    print(0, 0, 0, 0, 0, 0, 0)
    sys.exit(0)

for line in _f:
    try:
        obj = json.loads(line)
    except Exception:
        continue
    if obj.get('type') == 'compaction':
        compactions += 1
    usage = obj.get('message', {}).get('usage', {})
    if usage:
        cache_read  += usage.get('cache_read_input_tokens', 0)
        cache_create += usage.get('cache_creation_input_tokens', 0)
        inp          += usage.get('input_tokens', 0)
    for block in obj.get('message', {}).get('content', []):
        if not isinstance(block, dict):
            continue
        if block.get('type') == 'tool_use':
            tool_uses += 1
            name = block.get('name', '')
            if name.startswith('mcp__'):
                mcp_calls += 1
                parts = name.split('__')
                if len(parts) >= 2:
                    mcp_servers.add(parts[1])
            elif name == 'Agent':
                agent_spawns += 1
        if block.get('type') == 'tool_result' and block.get('is_error'):
            tool_errors += 1

total = inp + cache_read + cache_create
cache_pct = int(cache_read / total * 100) if total > 0 else 0
print(tool_uses, tool_errors, cache_pct, compactions, mcp_calls, len(mcp_servers), agent_spawns)
PYEOF
  )
  read TOOL_USES TOOL_ERRORS CACHE_PCT COMPACT_COUNT \
       MCP_CALLS MCP_SERVERS AGENT_SPAWNS <<< "$STATS"
fi

# Tool success rate
if [ "${TOOL_USES:-0}" -gt 0 ]; then
  SUCCESS=$(awk "BEGIN {printf \"%d\", ($TOOL_USES - $TOOL_ERRORS) / $TOOL_USES * 100}")
  if   [ "$SUCCESS" -ge 90 ]; then TOOL_COLOR=$GREEN
  elif [ "$SUCCESS" -ge 75 ]; then TOOL_COLOR=$YELLOW
  else                              TOOL_COLOR=$RED; fi
  TOOL_STR="${SEP2}🔧 ${TOOL_COLOR}${SUCCESS}%${RESET} ${DIM}(${TOOL_USES})${RESET}"
fi

# Cache hit rate
if [ "${CACHE_PCT:-0}" -gt 0 ]; then
  if   [ "$CACHE_PCT" -ge 70 ]; then CACHE_COLOR=$GREEN
  elif [ "$CACHE_PCT" -ge 40 ]; then CACHE_COLOR=$YELLOW
  else                               CACHE_COLOR=$RED; fi
  CACHE_STR="${SEP2}💾 ${CACHE_COLOR}${CACHE_PCT}%${RESET}"
fi

# Compaction count (only if > 0)
[ "${COMPACT_COUNT:-0}" -gt 0 ] && \
  COMPACT_STR=" ${DIM}🔄${COMPACT_COUNT}${RESET}"

# MCP call count + active servers
[ "${MCP_CALLS:-0}" -gt 0 ] && \
  MCP_STR="${SEP2}🔌 ${MCP_CALLS} ${DIM}×${MCP_SERVERS}${RESET}"

# Agent spawns
[ "${AGENT_SPAWNS:-0}" -gt 0 ] && \
  AGENT_STR="${SEP2}🤖 ${AGENT_SPAWNS}${RESET}"

# ── Multi-session detection (other JSONL modified in last 10 min) ─────────────
MULTI_STR=""
OTHER_SESSIONS=0
while IFS= read -r f; do
  [ "$f" = "$JSONL_BASH" ] && continue
  FAGE=$(( NOW_S - $(date -r "$f" +%s 2>/dev/null || echo 0) ))
  [ "$FAGE" -lt 600 ] && OTHER_SESSIONS=$(( OTHER_SESSIONS + 1 ))
done < <(find "$HOME/.claude/projects" -maxdepth 2 -name "*.jsonl" 2>/dev/null)
[ "$OTHER_SESSIONS" -gt 0 ] && \
  MULTI_STR="${SEP2}${YELLOW}⚠️ ×${OTHER_SESSIONS}${RESET}"

# ── Recommendation (highest priority first) ───────────────────────────────────
TIP_STR=""
if   [ "${CTX_INT:-0}" -ge 90 ];                          then TIP_STR="${SEP2}${RED}💡 compact NOW${RESET}"
elif [ "${CTX_INT:-0}" -ge 75 ];                          then TIP_STR="${SEP2}${YELLOW}💡 compact soon${RESET}"
elif [ "${SUCCESS:-100}" -lt 75 ] 2>/dev/null;            then TIP_STR="${SEP2}${RED}💡 check tool errors${RESET}"
elif [ "${CACHE_PCT:-100}" -lt 30 ] 2>/dev/null;          then TIP_STR="${SEP2}${YELLOW}💡 cache cold${RESET}"
fi

# ── Project path (fish-style truncation) ──────────────────────────────────────
NORM_DIR=$(printf '%s' "$CURRENT_DIR" | sed 's/\\\\/\//g; s/\\/\//g')
PATH_TILDE=$(printf '%s' "$NORM_DIR" | sed "s|^$HOME|~|")
PROJECT_PATH=$(printf '%s' "$PATH_TILDE" | awk -F'/' '{
  if (length($0) <= 25) { print $0; exit }
  result = $1
  for (i=2; i<=NF; i++) {
    if (i == NF) result = result "/" $i
    else result = result "/" substr($i, 1, 1)
  }
  print result
}')

# ── OSC8 clickable hyperlink for project path ─────────────────────────────────
OSC8_OPEN=""; OSC8_CLOSE=""
if [ -n "$WT_SESSION" ] || \
   [ "$TERM_PROGRAM" = "WezTerm" ] || \
   [ "$TERM_PROGRAM" = "iTerm.app" ] || \
   [ "$TERM_PROGRAM" = "vscode" ]; then
  FILE_URI="file://$NORM_DIR"
  OSC8_OPEN="\033]8;;${FILE_URI}\033\\"
  OSC8_CLOSE="\033]8;;\033\\"
fi

# ── Terminal-width-aware line 1 (drop widgets when narrow) ────────────────────
TERM_WIDTH=${COLUMNS:-$(tput cols 2>/dev/null || stty size </dev/tty 2>/dev/null | awk '{print $2}')}
[ -z "${TERM_WIDTH}" ] || ! [ "${TERM_WIDTH}" -gt 0 ] 2>/dev/null && TERM_WIDTH=80
if [ "${TERM_WIDTH:-120}" -lt 100 ] 2>/dev/null; then
  BURN_STR=""; LINES_STR=""; MCP_STR=""; AGENT_STR=""
fi
if [ "${TERM_WIDTH:-120}" -lt 80 ] 2>/dev/null; then
  if [ -n "$GIT_STR" ]; then
    BR=$(git branch --show-current 2>/dev/null)
    [ -n "$BR" ] && GIT_STR="  ⎇ ${CYAN}${BR}${RESET}" || GIT_STR=""
  fi
fi

# ── Update state file ─────────────────────────────────────────────────────────
{
  echo "last_render=$NOW_S"
  echo "peak_ctx=$PEAK_CTX"
  echo "last_sid=${SESSION_ID:-$LAST_SID}"
  echo "t_uses=${TOOL_USES:-$LAST_TOOL_USES}"
  echo "t_errors=${TOOL_ERRORS:-$LAST_TOOL_ERRORS}"
  echo "cache_pct=${CACHE_PCT:-$LAST_CACHE_PCT}"
  echo "compact=${COMPACT_COUNT:-$LAST_COMPACT}"
  echo "mcp_calls=${MCP_CALLS:-$LAST_MCP_CALLS}"
  echo "mcp_servers=${MCP_SERVERS:-$LAST_MCP_SERVERS}"
  echo "agent_spawns=${AGENT_SPAWNS:-$LAST_AGENT_SPAWNS}"
} > "$STATE"

# ── Assemble output ───────────────────────────────────────────────────────────
# Line 1: identity + navigation
echo -e "${BOLD}${MODEL_COLOR}${MODEL_ICON} ${MODEL}${RESET}${SEP}${OSC8_OPEN}📁 ${MAGENTA}${PROJECT_PATH}${RESET}${OSC8_CLOSE}${GIT_STR}${SEP}💰 ${COST_COLOR}CA\$${COST_FMT}${RESET}${BURN_STR}"
# Line 2: session health
echo -e "🧠 ${CTX_COLOR}${CTX_INT}%${RESET}${PEAK_STR} ${DIM}[${CTX_COLOR}${BAR}${RESET}${DIM}]${RESET}${COMPACT_STR}${LINES_STR}${TOOL_STR}${CACHE_STR}${MCP_STR}${AGENT_STR}${MULTI_STR}${TIP_STR}"
# Line 3: timers + rate limits (only rendered when at least one is available)
LINE3=""
[ -n "$BLOCK_STR"     ] && LINE3="${BLOCK_STR}"
[ -n "$VEL_STR"       ] && {
  [ -n "$LINE3" ] && LINE3="${LINE3}${SEP}"
  LINE3="${LINE3}${VEL_STR}"
}
[ -n "$SEVEN_DAY_STR" ] && {
  [ -n "$LINE3" ] && LINE3="${LINE3}${SEP}"
  LINE3="${LINE3}${SEVEN_DAY_STR}"
}
[ -n "$LINE3" ] && echo -e "$LINE3"
exit 0
