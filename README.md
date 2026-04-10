# claude-code-statusline

A rich, colored status bar for [Claude Code](https://claude.ai/code) showing model, project, cost, context usage, git state, tool stats, and more — all in one line.

```
● Sonnet 4.6  │  📁 MyProject  🌿 main ~2?1  │  💰 CA$1.56 ~CA$1.33/hr  │  🧠 26% [██░░░░░░░░] ⏱ 132h  │  ✏️ +199/-20  │  🔧 91% (84)  │  💾 97%
```

## What each section means

| Section | Description |
|---|---|
| `◆/●/○ Model` | Model tier — Opus (red), Sonnet (green), Haiku (cyan) |
| `📁 Project` | Current project name |
| `🌿 branch +S~U?T` | Git branch + staged / unstaged / untracked counts |
| `💰 CA$X.XX` | Session cost in CAD (live rate via frankfurter.app, cached daily) |
| `~CA$X.XX/hr` | Burn rate |
| `🧠 X% [████░░░░░░] ⏱ Xh` | Context usage, progress bar, estimated time before compaction |
| `🔄N` | Compaction count (only shown if > 0) |
| `✏️ +X/-X` | Lines added / removed this session |
| `🔧 X% (N)` | Tool success rate and total call count |
| `💾 X%` | Cache hit rate |
| `⚠️ N other session(s)` | Other active Claude Code sessions detected |
| `💡 compact NOW/soon` | Contextual tip when context is getting full |

## Requirements

| Platform | Requirements |
|---|---|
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
