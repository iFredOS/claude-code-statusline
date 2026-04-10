# install-statusline.ps1 — Claude Code statusline installer for Windows
# Usage: powershell -ExecutionPolicy Bypass -File install-statusline.ps1
#   OR:  Right-click → Run with PowerShell

#Requires -Version 5.1

$ErrorActionPreference = 'Stop'

$ClaudeDir  = "$env:USERPROFILE\.claude"
$Statusline = "$ClaudeDir\statusline.sh"
$Settings   = "$ClaudeDir\settings.json"

# --- Prerequisites ---
Write-Host "Checking prerequisites..."

if (-not (Get-Command jq -ErrorAction SilentlyContinue)) {
    Write-Host ""
    Write-Host "ERROR: jq not found." -ForegroundColor Red
    Write-Host "  Install with one of:"
    Write-Host "    winget install jqlang.jq"
    Write-Host "    choco install jq"
    Write-Host "    scoop install jq"
    exit 1
}

$python = $null
foreach ($cmd in @('python3','python')) {
    if (Get-Command $cmd -ErrorAction SilentlyContinue) { $python = $cmd; break }
}
if (-not $python) {
    Write-Host ""
    Write-Host "ERROR: python3 not found. Install Python 3 from https://python.org" -ForegroundColor Red
    exit 1
}

Write-Host "  jq:      $(jq --version)"
Write-Host "  python:  $((& $python --version 2>&1))"

# --- Create ~/.claude if needed ---
New-Item -ItemType Directory -Force -Path $ClaudeDir | Out-Null

# --- Derive Git Bash path for settings.json command ---
# e.g. C:\Users\fcote  →  /c/Users/fcote
$drive    = $env:USERPROFILE[0].ToString().ToLower()
$rest     = $env:USERPROFILE.Substring(2) -replace '\\','/'
$GitBashHome = "/$drive$rest"
$Command  = "bash $GitBashHome/.claude/statusline.sh"

# --- Write statusline.sh (LF line endings, UTF-8 no BOM) ---
Write-Host "Writing $Statusline ..."

$ScriptContent = @'
#!/bin/bash
input=$(cat)

# --- Parse JSON ---
MODEL=$(echo "$input"      | jq -r '.model.display_name // "Unknown"')
CURRENT_DIR=$(echo "$input" | jq -r '.workspace.current_dir // ""')
COST=$(echo "$input"       | jq -r '.cost.total_cost_usd // 0')
CTX_PCT=$(echo "$input"    | jq -r '.context_window.used_percentage // 0')
CTX_TOKENS=$(echo "$input" | jq -r '.context_window.total_input_tokens // 0')
CTX_SIZE=$(echo "$input"   | jq -r '.context_window.context_window_size // 200000')
ADDED=$(echo "$input"      | jq -r '.cost.total_lines_added // 0')
REMOVED=$(echo "$input"    | jq -r '.cost.total_lines_removed // 0')
WALL_MS=$(echo "$input"    | jq -r '.cost.total_duration_ms // 0')

# --- ANSI Colors ---
RESET='\033[0m'
BOLD='\033[1m'
BLACK='\033[30m'
RED='\033[31m'
GREEN='\033[32m'
YELLOW='\033[33m'
BLUE='\033[34m'
MAGENTA='\033[35m'
CYAN='\033[36m'
WHITE='\033[37m'
ORANGE='\033[38;5;208m'
PURPLE='\033[38;5;141m'
BG_DARK='\033[48;5;235m'
DIM='\033[2m'

# --- Section separator ---
SEP="${RESET}  ${DIM}│${RESET}  "

# --- Model color by tier ---
case "$MODEL" in
  *Opus*)   MODEL_COLOR=$RED;    MODEL_ICON="◆" ;;
  *Sonnet*) MODEL_COLOR=$GREEN;  MODEL_ICON="●" ;;
  *Haiku*)  MODEL_COLOR=$CYAN;   MODEL_ICON="○" ;;
  *)        MODEL_COLOR=$WHITE;  MODEL_ICON="·" ;;
esac

# --- USD → CAD rate (daily cache, fallback 1.38) ---
RATE_CACHE="$HOME/.claude/usd_cad_rate.cache"
CAD_RATE="1.38"
NEED_FETCH=1
if [ -f "$RATE_CACHE" ]; then
  CACHE_AGE=$(( $(date +%s) - $(date -r "$RATE_CACHE" +%s 2>/dev/null || echo 0) ))
  if [ "$CACHE_AGE" -lt 86400 ]; then
    CACHED=$(cat "$RATE_CACHE" 2>/dev/null)
    [ -n "$CACHED" ] && CAD_RATE="$CACHED" && NEED_FETCH=0
  fi
fi
if [ "$NEED_FETCH" = "1" ]; then
  FETCHED=$(curl -sf --max-time 3 "https://api.frankfurter.app/latest?from=USD&to=CAD" \
    | jq -r '.rates.CAD // empty' 2>/dev/null)
  if [ -n "$FETCHED" ]; then
    CAD_RATE="$FETCHED"
    echo "$CAD_RATE" > "$RATE_CACHE"
  fi
fi

# --- Cost color by spend (convert USD → CAD) ---
COST_CAD=$(awk "BEGIN {printf \"%.4f\", $COST * $CAD_RATE}")
COST_FMT=$(printf '%.2f' "$COST_CAD")
COST_VAL=$(awk "BEGIN {printf \"%d\", $COST_CAD * 100}")
if   [ "${COST_VAL:-0}" -lt 50  ] 2>/dev/null; then COST_COLOR=$GREEN
elif [ "${COST_VAL:-0}" -lt 200 ] 2>/dev/null; then COST_COLOR=$YELLOW
else                                                  COST_COLOR=$RED; fi

# --- Context % color: green → yellow → red ---
CTX_INT=$(printf '%.0f' "$CTX_PCT")
if   [ "$CTX_INT" -lt 50 ]; then CTX_COLOR=$GREEN;  CTX_ICON="▓"
elif [ "$CTX_INT" -lt 75 ]; then CTX_COLOR=$YELLOW; CTX_ICON="▒"
elif [ "$CTX_INT" -lt 90 ]; then CTX_COLOR=$ORANGE; CTX_ICON="░"
else                              CTX_COLOR=$RED;    CTX_ICON="!"; fi

# --- Context bar (10 chars) ---
FILLED=$(( CTX_INT / 10 ))
BAR=""
for i in $(seq 1 10); do
  if [ $i -le $FILLED ]; then BAR="${BAR}█"
  else                         BAR="${BAR}░"; fi
done

# --- Time-to-compact estimate ---
VEL_STR=""
if [ "$WALL_MS" -gt 0 ] && [ "$CTX_TOKENS" -gt 0 ]; then
  WALL_MIN=$(awk "BEGIN {printf \"%.4f\", $WALL_MS / 60000}")
  VEL=$(awk "BEGIN {printf \"%d\", $CTX_TOKENS / $WALL_MIN}")
  REMAINING=$(( CTX_SIZE - CTX_TOKENS ))
  if [ -n "$VEL" ] && [ "$VEL" -gt 0 ] 2>/dev/null; then
    MINS=$(awk "BEGIN {printf \"%d\", $REMAINING / $VEL}")
    if [ -n "$MINS" ] && [ "$MINS" -gt 0 ] 2>/dev/null; then
      if [ "$MINS" -ge 60 ]; then
        HRS=$(( MINS / 60 )); REM=$(( MINS % 60 ))
        VEL_STR=" ${CYAN}⏱  ${HRS}h${REM}m${RESET}"
      else
        VEL_STR=" ${CYAN}⏱ ${MINS}m${RESET}"
      fi
    fi
  fi
fi

# --- Git branch + dirty indicators ---
GIT_STR=""
if git rev-parse --git-dir > /dev/null 2>&1; then
  BRANCH=$(git branch --show-current 2>/dev/null)
  if [ -n "$BRANCH" ]; then
    STAGED=$(git diff --cached --name-only 2>/dev/null | wc -l | tr -d ' ')
    UNSTAGED=$(git diff --name-only 2>/dev/null | wc -l | tr -d ' ')
    UNTRACKED=$(git ls-files --others --exclude-standard 2>/dev/null | wc -l | tr -d ' ')
    DIRTY=""
    [ "$STAGED"    -gt 0 ] && DIRTY="${DIRTY}${GREEN}+${STAGED}${RESET}"
    [ "$UNSTAGED"  -gt 0 ] && DIRTY="${DIRTY}${YELLOW}~${UNSTAGED}${RESET}"
    [ "$UNTRACKED" -gt 0 ] && DIRTY="${DIRTY}${RED}?${UNTRACKED}${RESET}"
    [ -n "$DIRTY" ] && DIRTY=" ${DIRTY}"
    GIT_STR="  🌿 ${CYAN}${BRANCH}${RESET}${DIRTY}"
  fi
fi

# --- Lines added/removed ---
LINES_STR="${GREEN}+${ADDED}${RESET}${DIM}/${RESET}${RED}-${REMOVED}${RESET}"

# --- Burn rate (CA$/hr) ---
BURN_STR=""
if [ "$WALL_MS" -gt 0 ]; then
  BURN=$(awk "BEGIN {printf \"%.2f\", $COST_CAD / ($WALL_MS / 3600000)}")
  BURN_STR=" ${DIM}~CA\$${BURN}/hr${RESET}"
fi

# --- JSONL stats: tool success, cache hit rate, compaction count ---
TOOL_STR=""; CACHE_STR=""; COMPACT_STR=""
PROJ_SLUG=$(echo "$CURRENT_DIR" | sed 's/[\\\/: ]/-/g')
PROJ_DIR="$HOME/.claude/projects/$PROJ_SLUG"
JSONL=$(ls -t "$PROJ_DIR"/*.jsonl 2>/dev/null | head -1)
if [ -n "$JSONL" ] && [ -f "$JSONL" ]; then
  # Single python3 pass: tool success + cache hit + compaction count
  STATS=$(python3 - "$JSONL" 2>/dev/null <<'PYEOF'
import json, sys
tool_uses = 0; tool_errors = 0
cache_read = 0; cache_create = 0; inp = 0; compactions = 0
for line in open(sys.argv[1]):
    try:
        obj = json.loads(line)
        if obj.get('type') == 'compaction': compactions += 1
        usage = obj.get('message', {}).get('usage', {})
        if usage:
            cache_read += usage.get('cache_read_input_tokens', 0)
            cache_create += usage.get('cache_creation_input_tokens', 0)
            inp += usage.get('input_tokens', 0)
        for block in obj.get('message', {}).get('content', []):
            if not isinstance(block, dict): continue
            if block.get('type') == 'tool_use': tool_uses += 1
            if block.get('type') == 'tool_result' and block.get('is_error'): tool_errors += 1
    except: pass
total = inp + cache_read + cache_create
cache_pct = int(cache_read / total * 100) if total > 0 else 0
print(tool_uses, tool_errors, cache_pct, compactions)
PYEOF
  )
  read TOOL_USES TOOL_ERRORS CACHE_PCT COMPACT_COUNT <<< "$STATS"

  # Tool success rate
  if [ "${TOOL_USES:-0}" -gt 0 ]; then
    SUCCESS=$(awk "BEGIN {printf \"%d\", ($TOOL_USES - $TOOL_ERRORS) / $TOOL_USES * 100}")
    if   [ "$SUCCESS" -ge 90 ]; then TOOL_COLOR=$GREEN
    elif [ "$SUCCESS" -ge 75 ]; then TOOL_COLOR=$YELLOW
    else                              TOOL_COLOR=$RED; fi
    TOOL_STR="${SEP}🔧 ${TOOL_COLOR}${SUCCESS}%${RESET} ${DIM}(${TOOL_USES})${RESET}"
  fi

  # Cache hit rate
  if [ "${CACHE_PCT:-0}" -gt 0 ]; then
    if   [ "$CACHE_PCT" -ge 70 ]; then CACHE_COLOR=$GREEN
    elif [ "$CACHE_PCT" -ge 40 ]; then CACHE_COLOR=$YELLOW
    else                               CACHE_COLOR=$RED; fi
    CACHE_STR="${SEP}💾 ${CACHE_COLOR}${CACHE_PCT}%${RESET}"
  fi

  # Compaction count (only if > 0)
  if [ "${COMPACT_COUNT:-0}" -gt 0 ]; then
    COMPACT_STR=" ${DIM}🔄${COMPACT_COUNT}${RESET}"
  fi
fi

# --- Multi-session detection (other JSONL modified in last 10 min) ---
MULTI_STR=""
NOW=$(date +%s)
OTHER_SESSIONS=0
while IFS= read -r f; do
  [ "$f" = "$JSONL" ] && continue
  FAGE=$(( NOW - $(date -r "$f" +%s 2>/dev/null || echo 0) ))
  [ "$FAGE" -lt 600 ] && OTHER_SESSIONS=$(( OTHER_SESSIONS + 1 ))
done < <(find "$HOME/.claude/projects" -maxdepth 2 -name "*.jsonl" 2>/dev/null)
[ "$OTHER_SESSIONS" -gt 0 ] && MULTI_STR="${SEP}${YELLOW}⚠️  ${OTHER_SESSIONS} other session(s)${RESET}"

# --- Recommendation (highest priority first) ---
TIP_STR=""
if   [ "${CTX_INT:-0}" -ge 90 ];                          then TIP_STR="${SEP}${RED}💡 compact NOW${RESET}"
elif [ "${CTX_INT:-0}" -ge 75 ];                          then TIP_STR="${SEP}${YELLOW}💡 compact soon${RESET}"
elif [ "${SUCCESS:-100}" -lt 75 ] 2>/dev/null;            then TIP_STR="${SEP}${RED}💡 check tool errors${RESET}"
elif [ "${CACHE_PCT:-100}" -lt 30 ] 2>/dev/null;          then TIP_STR="${SEP}${YELLOW}💡 cache cold${RESET}"
fi

# --- Project name (handle both / and \ path separators) ---
PROJECT=$(echo "$CURRENT_DIR" | awk -F'\\\\' '{print $NF}' | awk -F'/' '{print $NF}')

# --- Assemble status line ---
echo -e "${BOLD}${MODEL_COLOR}${MODEL_ICON} ${MODEL}${RESET}${SEP}📁 ${MAGENTA}${PROJECT}${RESET}${GIT_STR}${SEP}💰 ${COST_COLOR}CA\$${COST_FMT}${RESET}${BURN_STR}${SEP}🧠 ${CTX_COLOR}${CTX_INT}%${RESET} ${DIM}[${CTX_COLOR}${BAR}${RESET}${DIM}]${RESET}${VEL_STR}${COMPACT_STR}${SEP}✏️  ${LINES_STR}${SEP}🔧 ${TOOL_COLOR}${SUCCESS:-?}%${RESET}${CACHE_STR}${MULTI_STR}${TIP_STR}"
'@

# Write with LF line endings and UTF-8 no BOM
$Utf8NoBom = New-Object System.Text.UTF8Encoding $false
$LF = $ScriptContent -replace "`r`n", "`n" -replace "`r", "`n"
[System.IO.File]::WriteAllText($Statusline, $LF, $Utf8NoBom)
Write-Host "  Written."

# --- Update ~/.claude/settings.json ---
Write-Host "Updating $Settings ..."

if (Test-Path $Settings) {
    $json = Get-Content $Settings -Raw -Encoding UTF8 | ConvertFrom-Json
} else {
    $json = [PSCustomObject]@{}
}

$statusLineObj = [PSCustomObject]@{
    type    = "command"
    command = $Command
    padding = 0
}

# Add or replace statusLine key
if ($json.PSObject.Properties['statusLine']) {
    $json.statusLine = $statusLineObj
} else {
    $json | Add-Member -NotePropertyName statusLine -NotePropertyValue $statusLineObj
}

$json | ConvertTo-Json -Depth 10 | ForEach-Object { $_ -replace "`r`n", "`n" } |
    ForEach-Object { [System.IO.File]::WriteAllText($Settings, $_, $Utf8NoBom) }

Write-Host "  statusLine.command set to: $Command"
Write-Host ""
Write-Host "Done! Restart Claude Code to activate the statusline." -ForegroundColor Green
Write-Host ""
Write-Host "Requires: jq (installed), python3 (installed)"
Write-Host "Optional: curl in Git Bash (for live CAD rate — falls back to 1.38)"
