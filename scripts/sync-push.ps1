$ErrorActionPreference = "Stop"

$Repo = Split-Path $PSScriptRoot -Parent
$ClaudeHome = Join-Path $env:USERPROFILE ".claude"

Write-Host ""
Write-Host "========================================"
Write-Host " PUSH LOCAL CONFIG TO REPOSITORY"
Write-Host "========================================"
Write-Host ""

if (-not (Test-Path "$Repo\.git")) {
    throw "Repository not found: $Repo"
}

if (-not (Test-Path "$ClaudeHome\CLAUDE.md")) {
    throw "Global CLAUDE.md not found."
}

Copy-Item `
    "$ClaudeHome\CLAUDE.md" `
    "$Repo\claude\CLAUDE.md" `
    -Force

$SourceRules = "$ClaudeHome\rules"
$TargetRules = "$Repo\claude\rules"

New-Item -ItemType Directory -Force -Path $TargetRules | Out-Null

if (Test-Path $SourceRules) {

    Get-ChildItem $TargetRules -Force -ErrorAction SilentlyContinue |
        Remove-Item -Recurse -Force

    Copy-Item `
        "$SourceRules\*" `
        $TargetRules `
        -Recurse `
        -Force
}

Write-Host "Claude configuration copied to repository."
Write-Host ""

$Hash = (Get-FileHash "$Repo\claude\CLAUDE.md" -Algorithm SHA256).Hash

Write-Host "CLAUDE.md SHA256:"
Write-Host $Hash

Write-Host ""
Write-Host "Git status:"
git -C $Repo status --short

Write-Host ""
Write-Host "No commit or push was performed automatically."
