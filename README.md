# cc-hud

![version](https://img.shields.io/badge/version-1.1.0-blue)
![platform](https://img.shields.io/badge/platform-macOS%20%7C%20Linux%20%7C%20Windows-lightgrey)
![license](https://img.shields.io/badge/license-MIT-green)

A rich, colored 2-line HUD for [Claude Code](https://claude.ai/code) — model tier, project, git state, cost, context usage, tool stats, cache hit rate, and contextual tips.

```
● Sonnet 4.6  │  📁 MyProject  🌿 main ~2?1  │  💰 CA$1.56 ~CA$1.33/hr  │  ✏️ +199/-20
🧠 26% [██░░░░░░░░] ⏱ 132h  │  🔧 91% (84)  │  💾 97%
```

![screenshot](screenshots/Screenshot%202026-04-10%20194239.png)

## What each section means

| Section | Line | Description |
|---------|------|-------------|
| `◆/●/○ Model` | 1 | Model tier — Opus (red ◆), Sonnet (green ●), Haiku (cyan ○) |
| `📁 Project` | 1 | Current project name |
| `🌿 branch +S~U?T` | 1 | Git branch + staged / unstaged / untracked counts |
| `💰 CA$X.XX` | 1 | Session cost in CAD (live rate via frankfurter.app, cached daily) |
| `~CA$X.XX/hr` | 1 | Burn rate |
| `✏️ +X/-X` | 1 | Lines added / removed this session |
| `🧠 X% [████░░░░░░] ⏱ Xh` | 2 | Context usage, progress bar, estimated time before compaction |
| `🔄N` | 2 | Compaction count (only shown if > 0) |
| `🔧 X% (N)` | 2 | Tool success rate and total call count |
| `💾 X%` | 2 | Cache hit rate |
| `⚠️ N other session(s)` | 2 | Other active Claude Code sessions detected |
| `💡 compact NOW/soon` | 2 | Contextual tip when context is getting full |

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

### v1.1.0
- Split statusline into 2 lines: identity/navigation on line 1, session health on line 2
- Fixes overflow on standard-width terminals

### v1.0.0
- Initial release: model tier, project, git state, cost, burn rate, context bar, time-to-compact, lines added/removed, tool success rate, cache hit rate, multi-session detection, contextual tips

## License

MIT — see [LICENSE](LICENSE)
