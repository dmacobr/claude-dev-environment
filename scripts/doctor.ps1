$ErrorActionPreference = "Continue"

$Repo = Split-Path $PSScriptRoot -Parent

$ClaudeFile = "$env:USERPROFILE\.claude\CLAUDE.md"
$RepoClaude = "$Repo\claude\CLAUDE.md"

function Show-Command {
    param(
        [string]$Name,
        [string[]]$Arguments
    )

    if (Get-Command $Name -ErrorAction SilentlyContinue) {

        $Output = & $Name @Arguments 2>&1 |
            Select-Object -First 1

        Write-Host "$Name : OK - $Output"
    }
    else {
        Write-Host "$Name : MISSING"
    }
}

Write-Host ""
Write-Host "========================================"
Write-Host " DEVELOPMENT ENVIRONMENT DOCTOR"
Write-Host "========================================"

Write-Host ""
Write-Host "Computer: $env:COMPUTERNAME"
Write-Host "User:     $env:USERNAME"

Write-Host ""
Write-Host "TOOLS"
Write-Host "-----"

Show-Command "git" @("--version")
Show-Command "gh" @("--version")
Show-Command "node" @("--version")
Show-Command "npm" @("--version")
Show-Command "python" @("--version")
Show-Command "uv" @("--version")
Show-Command "aws" @("--version")
Show-Command "claude" @("--version")
Show-Command "codex" @("--version")

Write-Host ""
Write-Host "GLOBAL CLAUDE.md"
Write-Host "----------------"

if (
    (Test-Path $ClaudeFile) -and
    (Test-Path $RepoClaude)
) {

    $LocalHash = (
        Get-FileHash $ClaudeFile -Algorithm SHA256
    ).Hash

    $RepoHash = (
        Get-FileHash $RepoClaude -Algorithm SHA256
    ).Hash

    Write-Host "Local: $LocalHash"
    Write-Host "Repo : $RepoHash"

    if ($LocalHash -eq $RepoHash) {
        Write-Host "Status: SYNCED"
    }
    else {
        Write-Host "Status: DIFFERENT"
    }
}
else {
    Write-Host "Status: MISSING"
}

Write-Host ""
Write-Host "CLAUDE PLUGINS"
Write-Host "--------------"

if (Get-Command claude -ErrorAction SilentlyContinue) {
    claude plugin list
}

Write-Host ""
Write-Host "MCP SERVERS"
Write-Host "-----------"

if (Get-Command claude -ErrorAction SilentlyContinue) {
    claude mcp list
}

Write-Host ""
Write-Host "CODEX GLOBAL SKILLS"
Write-Host "-------------------"

if (Get-Command npx -ErrorAction SilentlyContinue) {
    npx -y skills@latest ls -g -a codex
}

Write-Host ""
Write-Host "GITHUB MCP"
Write-Host "----------"

$GitHubMcp = "$env:USERPROFILE\Tools\github-mcp-server\github-mcp-server.exe"

if (Test-Path $GitHubMcp) {
    & $GitHubMcp --version
}
else {
    Write-Host "MISSING"
}

Write-Host ""
Write-Host "CODEX MCP"
Write-Host "---------"

$CodexMcp = "$env:USERPROFILE\codex-cli-mcp-tool"

if (Test-Path "$CodexMcp\.git") {
    git -C $CodexMcp rev-parse HEAD
}
else {
    Write-Host "MISSING"
}

Write-Host ""
Write-Host "REPOSITORY"
Write-Host "----------"

git -C $Repo status

Write-Host ""
Write-Host "========================================"
Write-Host " END"
Write-Host "========================================"