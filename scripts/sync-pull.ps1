Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$Repo = Split-Path $PSScriptRoot -Parent
$ClaudeHome = "$env:USERPROFILE\.claude"

Write-Host ""
Write-Host "=== SYNC REPOSITORY -> LOCAL ==="

git -C $Repo pull --ff-only

New-Item -ItemType Directory -Force $ClaudeHome |
    Out-Null

$BackupDir = "$ClaudeHome\backups\sync"

New-Item -ItemType Directory -Force $BackupDir |
    Out-Null

if (Test-Path "$ClaudeHome\CLAUDE.md") {

    $Timestamp = Get-Date -Format "yyyyMMdd-HHmmss"

    Copy-Item `
        "$ClaudeHome\CLAUDE.md" `
        "$BackupDir\CLAUDE-$Timestamp.md" `
        -Force
}

Copy-Item `
    "$Repo\claude\CLAUDE.md" `
    "$ClaudeHome\CLAUDE.md" `
    -Force

$RepoRules = "$Repo\claude\rules"
$LocalRules = "$ClaudeHome\rules"

New-Item -ItemType Directory -Force $LocalRules |
    Out-Null

if (Test-Path $RepoRules) {

    Get-ChildItem $LocalRules -Force -ErrorAction SilentlyContinue |
        Remove-Item -Recurse -Force

    Copy-Item `
        "$RepoRules\*" `
        $LocalRules `
        -Recurse `
        -Force
}

Write-Host ""
Write-Host "Configuration synchronized."

Write-Host "SHA256:"

(Get-FileHash `
    "$ClaudeHome\CLAUDE.md" `
    -Algorithm SHA256
).Hash