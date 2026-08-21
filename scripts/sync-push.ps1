Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$Repo = Split-Path $PSScriptRoot -Parent
$ClaudeHome = "$env:USERPROFILE\.claude"

Write-Host ""
Write-Host "=== SYNC LOCAL -> REPOSITORY ==="

Copy-Item `
    "$ClaudeHome\CLAUDE.md" `
    "$Repo\claude\CLAUDE.md" `
    -Force

$SourceRules = "$ClaudeHome\rules"
$TargetRules = "$Repo\claude\rules"

New-Item -ItemType Directory -Force $TargetRules |
    Out-Null

if (Test-Path $SourceRules) {

    Get-ChildItem $TargetRules -Force -ErrorAction SilentlyContinue |
        Remove-Item -Recurse -Force

    Copy-Item `
        "$SourceRules\*" `
        $TargetRules `
        -Recurse `
        -Force
}

Write-Host ""
Write-Host "CLAUDE.md SHA256:"

(Get-FileHash `
    "$Repo\claude\CLAUDE.md" `
    -Algorithm SHA256
).Hash

Write-Host ""
Write-Host "Git status:"

git -C $Repo status --short

Write-Host ""
Write-Host "Review changes before commit/push."