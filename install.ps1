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

# --- Copy statusline.sh (LF line endings, UTF-8 no BOM) ---
Write-Host "Writing $Statusline ..."
$SourceScript = Join-Path $PSScriptRoot "statusline.sh"
if (-not (Test-Path $SourceScript)) {
    Write-Host "ERROR: statusline.sh not found next to install.ps1" -ForegroundColor Red
    exit 1
}
$Utf8NoBom = New-Object System.Text.UTF8Encoding $false
$Content = [System.IO.File]::ReadAllText($SourceScript)
$LF = $Content -replace "`r`n", "`n" -replace "`r", "`n"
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
