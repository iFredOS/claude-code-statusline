# cc-hud

![version](https://img.shields.io/badge/version-1.3.2-blue)
![platform](https://img.shields.io/badge/platform-macOS%20%7C%20Linux%20%7C%20Windows-lightgrey)
![license](https://img.shields.io/badge/license-MIT-green)

A rich, colored 2-line HUD for [Claude Code](https://claude.ai/code) — model tier, project, git state, cost, context usage, tool stats, cache hit rate, and contextual tips.

```
● Sonnet 4.6  ┃  📁 ~/D/S/MyProject  ⎇ main ~2?1  ┃  💰 CA$1.56 ~CA$1.33/hr
🧠 26% [██░░░░░░░░]  ·  🔧 91% (84)  ·  💾 97%  ·  🔌 12 ×3  ·  🤖 2
⧗ 3h42m 12%  ┃  ⏱  132h  ┃  📅 61%
```


## What each section means

| Section | Line | Description |
|---------|------|-------------|
| `◆/●/○ Model` | 1 | Model tier — Opus (red ◆), Sonnet (green ●), Haiku (cyan ○) |
| `📁 ~/d/p/project` | 1 | Fish-style abbreviated path (clickable in supported terminals) |
| `⎇ branch ~U?T` | 1 | Git branch + staged / unstaged / untracked counts; `⑂ name` if worktree |
| `💰 CA$X.XX` | 1 | Session cost in CAD (live rate via frankfurter.app, cached daily) |
| `~CA$X.XX/hr` | 1 | Burn rate (hidden on narrow terminals) |
| `✏️ +X/-X` | 2 | Lines added / removed (hidden when both zero or terminal narrow) |
| `🧠 X% [████░░░░░░]` | 2 | Context usage + progress bar; `pkX%` shows peak if 20%+ higher than current |
| `🔄N` | 2 | Compaction count (only shown if > 0) |
| `🔧 X% (N)` | 2 | Tool success rate and total call count |
| `💾 X%` | 2 | Cache hit rate |
| `🔌 N ×M` | 2 | MCP tool calls (N) across M distinct active servers |
| `🤖 N` | 2 | Subagent spawns this session |
| `⚠️ ×N` | 2 | Other active Claude Code sessions detected |
| `💡 compact NOW/soon` | 2 | Contextual tip when context is getting full |
| `⧗ Xh Xm N%` | 3 | Time until 5-hour rate-limit window resets + usage % (green/yellow/red) |
| `⏱  Xh Xm` | 3 | Estimated time before context window fills (compact predictor) |
| `📅 N%` | 3 | 7-day API usage percentage (green/yellow/red) |

## Requirements

| Platform | Requirements |
|----------|-------------|
| macOS / Linux | `jq` (`brew install jq`), `python3`, `curl` |
| Windows | `jq` (`winget install jqlang.jq`), `python3`, Git Bash |

## Install

### macOS / Linux

```bash
bash install.sh
```

### Windows

```powershell
powershell -ExecutionPolicy Bypass -File install.ps1
```

The installer:
1. Checks prerequisites
2. Writes `statusline.sh` to `~/.claude/statusline.sh`
3. Registers it in `~/.claude/settings.json` (preserving all existing settings)

Restart Claude Code after installing.

## Manual install

Copy `statusline.sh` to `~/.claude/statusline.sh`, then add to `~/.claude/settings.json`:

```json
{
  "statusLine": {
    "type": "command",
    "command": "bash /path/to/.claude/statusline.sh",
    "padding": 0
  }
}
```

On Windows, use the Git Bash path format: `bash /c/Users/YourName/.claude/statusline.sh`

## Changelog

### v1.3.2
- **Fix path showing `033[0m` as literal text (Windows Terminal, iTerm2):** OSC8 ST terminator (`ESC\`) caused a backslash collision with adjacent escape codes via `echo -e`; switched to BEL (`\007`) terminator.
- **Fix terminal width detection on macOS:** `stty size </dev/tty` fallback ensures correct width is detected even in a piped subprocess; conservative hard fallback changed from 120 → 80 columns.

### v1.3.1
- **Fix `📅` 7-day widget on Windows:** `transcript_path` backslashes in `@tsv` doubled, shifting numeric fields; last field also had a trailing `\r` from Windows CRLF. Fixed by extracting `transcript_path` separately and piping through `tr -d '\r'`.

### v1.3.0
- **Rate-limit timers:** block timer (`⧗`) now uses `rate_limits.five_hour.resets_at` from payload — exact countdown, no JSONL inference
- **7-day usage:** `📅 N%` widget on line 3 shows weekly API usage (green/yellow/red)
- **MCP stats:** `🔌 N ×M` shows total MCP tool calls and distinct active server count
- **Agent spawns:** `🤖 N` tracks subagent invocations per session
- **JSONL path:** `transcript_path` from payload replaces fragile PROJ_SLUG slug computation
- **Separators:** line 1 uses `┃`, line 2 uses `·` (two-tier visual hierarchy)
- **Git:** branch icon `🌿` → `⎇`; OMP-style dirty counts (`✎N ~N ?N`); hidden when zero
- **Lines stat:** `✏️` moved from line 1 to line 2

### v1.2.0
- **Line 3:** 5-hour Claude usage block timer (`⧗`) + compact predictor (`⏱`) moved from line 2
- **Performance:** single `jq` call replaces 9 serial calls; JSONL scan throttled to once per 2s
- **State file:** peak context % persisted across renders (`pk87%` indicator); session-aware reset
- **Fish-style path:** project path abbreviated to `~/d/S/project` when long
- **Terminal-width-aware:** burn rate + lines hidden at <100 cols; git dirty counts stripped at <80 cols
- **Git worktree:** `⑂ name` indicator when inside a linked worktree
- **Hide-when-empty:** lines added/removed hidden when both zero; line 3 omitted when no timers
- **OSC8 hyperlinks:** project path clickable in WezTerm, iTerm2, VS Code, Windows Terminal
- **Installer refactor:** `install.sh` / `install.ps1` now copy `statusline.sh` (single source of truth)

### v1.1.0
- Split statusline into 2 lines: identity/navigation on line 1, session health on line 2
- Fixes overflow on standard-width terminals

### v1.0.0
- Initial release: model tier, project, git state, cost, burn rate, context bar, time-to-compact, lines added/removed, tool success rate, cache hit rate, multi-session detection, contextual tips

## License

MIT — see [LICENSE](LICENSE)
