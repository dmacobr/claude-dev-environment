Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$Repo = Split-Path $PSScriptRoot -Parent
$ClaudeHome = "$env:USERPROFILE\.claude"
$ToolsHome = "$env:USERPROFILE\Tools"

$CodexVersion = "0.147.0"

$GitHubMcpVersion = "1.8.0"
$GitHubMcpExpectedHash = "E8CF444BC58DD3A47938504D4D85E338D76BF558AF463D252CBC554CCAC4C256"

$CodexMcpCommit = "e691e1c8e258573a7bdb54031deb19eb0b328d84"

function Refresh-Path {
    $machine = [Environment]::GetEnvironmentVariable("Path", "Machine")
    $user = [Environment]::GetEnvironmentVariable("Path", "User")

    $env:Path = "$machine;$user;$env:USERPROFILE\.local\bin"
}

function Has-Command {
    param([string]$Name)

    return $null -ne (
        Get-Command $Name -ErrorAction SilentlyContinue
    )
}

function Ensure-WingetPackage {
    param(
        [string]$Id,
        [string]$Command
    )

    if (Has-Command $Command) {
        Write-Host "[OK] $Command"
        return
    }

    Write-Host "[INSTALL] $Id"

    winget install `
        --id $Id `
        -e `
        --source winget `
        --accept-source-agreements `
        --accept-package-agreements

    Refresh-Path
}

function Has-Mcp {
    param([string]$Name)

    claude mcp get $Name *> $null

    return ($LASTEXITCODE -eq 0)
}

function Has-ClaudePlugin {
    param([string]$Plugin)

    $Output = claude plugin list 2>$null | Out-String

    return $Output.Contains($Plugin)
}

Write-Host ""
Write-Host "=============================================="
Write-Host " DMACO DEVELOPMENT ENVIRONMENT BOOTSTRAP"
Write-Host "=============================================="
Write-Host ""

if (-not (Has-Command "winget")) {
    throw "winget is required."
}

New-Item -ItemType Directory -Force $ClaudeHome | Out-Null
New-Item -ItemType Directory -Force $ToolsHome | Out-Null

# Base tools

Ensure-WingetPackage "Git.Git" "git"
Ensure-WingetPackage "GitHub.cli" "gh"
Ensure-WingetPackage "OpenJS.NodeJS.LTS" "node"
Ensure-WingetPackage "Python.Python.3.12" "python"
Ensure-WingetPackage "astral-sh.uv" "uv"
Ensure-WingetPackage "Amazon.AWSCLI" "aws"

Refresh-Path

# Claude Code

if (-not (Has-Command "claude")) {

    Write-Host "[INSTALL] Claude Code"

    $Installer = "$env:TEMP\claude-install.ps1"

    Invoke-WebRequest `
        "https://claude.ai/install.ps1" `
        -OutFile $Installer

    powershell `
        -ExecutionPolicy Bypass `
        -File $Installer

    Refresh-Path
}

if (-not (Has-Command "claude")) {
    throw "Claude Code installation failed."
}

Write-Host "[OK] $(claude --version)"

# Codex CLI

Write-Host "[INSTALL/UPDATE] Codex CLI"

npm install -g "@openai/codex@$CodexVersion"

Refresh-Path

if (-not (Has-Command "codex")) {
    throw "Codex installation failed."
}

Write-Host "[OK] $(codex --version)"

# Global Claude configuration

Write-Host "[CONFIG] Global CLAUDE.md"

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
        Remove-Item -Force -Recurse

    Copy-Item `
        "$RepoRules\*" `
        $LocalRules `
        -Force `
        -Recurse
}

# GitHub MCP Server

$GitHubMcpDir = "$ToolsHome\github-mcp-server"
$GitHubMcpExe = "$GitHubMcpDir\github-mcp-server.exe"

$InstallGitHubMcp = $true

if (Test-Path $GitHubMcpExe) {

    $Hash = (
        Get-FileHash $GitHubMcpExe -Algorithm SHA256
    ).Hash

    if ($Hash -eq $GitHubMcpExpectedHash) {
        $InstallGitHubMcp = $false
        Write-Host "[OK] GitHub MCP $GitHubMcpVersion"
    }
}

if ($InstallGitHubMcp) {

    Write-Host "[INSTALL] GitHub MCP $GitHubMcpVersion"

    New-Item -ItemType Directory -Force $GitHubMcpDir |
        Out-Null

    $Download = "$env:TEMP\github-mcp-download"

    Remove-Item `
        $Download `
        -Recurse `
        -Force `
        -ErrorAction SilentlyContinue

    New-Item -ItemType Directory -Force $Download |
        Out-Null

    gh release download `
        "v$GitHubMcpVersion" `
        --repo github/github-mcp-server `
        --pattern "*Windows*x86_64*.zip" `
        --dir $Download

    $Zip = Get-ChildItem $Download -Filter "*.zip" |
        Select-Object -First 1

    if (-not $Zip) {
        throw "GitHub MCP archive was not downloaded."
    }

    Expand-Archive `
        $Zip.FullName `
        $GitHubMcpDir `
        -Force

    if (-not (Test-Path $GitHubMcpExe)) {

        $Found = Get-ChildItem `
            $GitHubMcpDir `
            -Filter "github-mcp-server.exe" `
            -Recurse |
            Select-Object -First 1

        if ($Found) {
            Copy-Item $Found.FullName $GitHubMcpExe -Force
        }
    }

    if (-not (Test-Path $GitHubMcpExe)) {
        throw "GitHub MCP executable not found after extraction."
    }

    $Hash = (
        Get-FileHash $GitHubMcpExe -Algorithm SHA256
    ).Hash

    if ($Hash -ne $GitHubMcpExpectedHash) {
        throw "GitHub MCP SHA256 validation failed. Found: $Hash"
    }
}

# Codex MCP wrapper

$CodexMcpDir = "$env:USERPROFILE\codex-cli-mcp-tool"

if (-not (Test-Path "$CodexMcpDir\.git")) {

    Write-Host "[INSTALL] Codex CLI MCP wrapper"

    git clone `
        https://github.com/Mr-Tomahawk/codex-cli-mcp-tool `
        $CodexMcpDir
}

git -C $CodexMcpDir fetch origin
git -C $CodexMcpDir checkout $CodexMcpCommit

Push-Location $CodexMcpDir

npm ci
npm run build

Pop-Location

if (-not (Test-Path "$CodexMcpDir\dist\index.js")) {
    throw "Codex MCP build failed."
}

# Claude plugins

Write-Host "[PLUGIN] Caveman marketplace"

claude plugin marketplace add JuliusBrussee/caveman 2>$null

$Plugins = @(
    "caveman@caveman",
    "claude-md-management@claude-plugins-official",
    "code-simplifier@claude-plugins-official",
    "security-guidance@claude-plugins-official",
    "superpowers@claude-plugins-official"
)

foreach ($Plugin in $Plugins) {

    if (Has-ClaudePlugin $Plugin) {
        Write-Host "[OK] $Plugin"
    }
    else {
        Write-Host "[INSTALL PLUGIN] $Plugin"
        claude plugin install $Plugin
    }
}

# Caveman for Codex

Write-Host "[SKILLS] Caveman -> Codex"

npx -y skills@latest add `
    JuliusBrussee/caveman `
    --skill "*" `
    --global `
    --agent codex `
    --yes `
    --copy

# Context7

if (-not (Has-Mcp "context7")) {

    Write-Host "[MCP] context7"

    claude mcp add `
        --transport http `
        --scope user `
        context7 `
        https://mcp.context7.com/mcp
}

# GitHub MCP

if (-not (Has-Mcp "github")) {

    Write-Host "[MCP] github"

    claude mcp add `
        --scope user `
        github `
        -- `
        $GitHubMcpExe `
        --read-only `
        --toolsets repos,issues,pull_requests,actions,code_security `
        stdio `
        --oauth-scopes repo,read:org
}

# Codex MCP

if (-not (Has-Mcp "codex-cli")) {

    Write-Host "[MCP] codex-cli"

    claude mcp add `
        --scope user `
        codex-cli `
        -- `
        cmd /c node "$CodexMcpDir\dist\index.js"
}

# Gemini MCP

if (-not (Has-Mcp "gemini-cli")) {

    Write-Host "[MCP] gemini-cli"

    claude mcp add `
        --scope user `
        gemini-cli `
        -- `
        npx -y gemini-mcp-tool
}

# Playwright MCP

if (-not (Has-Mcp "playwright")) {

    Write-Host "[MCP] playwright"

    claude mcp add `
        --scope user `
        playwright `
        -- `
        npx "@playwright/mcp@latest"
}

Write-Host ""
Write-Host "[INFO] AWS MCP was intentionally skipped."
Write-Host "The reference machine currently reports MCP error -32602."
Write-Host ""

Write-Host "=============================================="
Write-Host " VALIDATION"
Write-Host "=============================================="

Write-Host "`nClaude"
claude --version

Write-Host "`nCodex"
codex --version

Write-Host "`nNode"
node --version

Write-Host "`nPython"
python --version

Write-Host "`nuv"
uv --version

Write-Host "`nAWS CLI"
aws --version

Write-Host "`nGitHub MCP"
& $GitHubMcpExe --version

Write-Host "`nClaude plugins"
claude plugin list

Write-Host "`nMCP servers"
claude mcp list

Write-Host "`nCodex skills"
npx -y skills@latest ls -g -a codex

Write-Host ""
Write-Host "=============================================="
Write-Host " BOOTSTRAP COMPLETE"
Write-Host "=============================================="
Write-Host ""
Write-Host "Run 'claude' to authenticate Claude if needed."
Write-Host ""