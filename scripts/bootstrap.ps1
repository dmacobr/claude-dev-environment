Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

# ============================================================
# DMACO DEVELOPMENT ENVIRONMENT
# ============================================================

$Repo = Split-Path $PSScriptRoot -Parent

$ClaudeHome = "$env:USERPROFILE\.claude"
$ToolsHome  = "$env:USERPROFILE\Tools"

# Reference versions
$CodexVersion = "0.147.0"

$GitHubMcpVersion = "1.8.0"
$GitHubMcpExpectedHash = "E8CF444BC58DD3A47938504D4D85E338D76BF558AF463D252CBC554CCAC4C256"

$CodexMcpCommit = "e691e1c8e258573a7bdb54031deb19eb0b328d84"

$DigitalOceanServices = "droplets,apps,databases,networking,spaces"


# ============================================================
# FUNCTIONS
# ============================================================

function Refresh-Path {

    $MachinePath = [Environment]::GetEnvironmentVariable(
        "Path",
        "Machine"
    )

    $UserPath = [Environment]::GetEnvironmentVariable(
        "Path",
        "User"
    )

    $env:Path = "$MachinePath;$UserPath;$env:USERPROFILE\.local\bin"
}


function Has-Command {

    param(
        [Parameter(Mandatory)]
        [string]$Name
    )

    return $null -ne (
        Get-Command $Name -ErrorAction SilentlyContinue
    )
}


function Ensure-WingetPackage {

    param(
        [Parameter(Mandatory)]
        [string]$Id,

        [Parameter(Mandatory)]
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

    if ($LASTEXITCODE -ne 0) {
        throw "winget installation failed: $Id"
    }

    Refresh-Path

    if (-not (Has-Command $Command)) {
        throw "Command '$Command' was not found after installing $Id."
    }
}


function Invoke-ClaudeNonFatal {

    param(
        [Parameter(Mandatory)]
        [string[]]$Arguments,

        [switch]$Quiet
    )

    $PreviousErrorActionPreference = $ErrorActionPreference

    try {

        $ErrorActionPreference = "SilentlyContinue"

        if ($Quiet) {

            & claude @Arguments *> $null

        }
        else {

            & claude @Arguments 2>&1 |
                ForEach-Object {
                    Write-Host $_
                }
        }

        return [int]$LASTEXITCODE
    }
    finally {

        $ErrorActionPreference = $PreviousErrorActionPreference
    }
}


function Get-ClaudeMarketplaceList {

    $PreviousErrorActionPreference = $ErrorActionPreference

    try {

        $ErrorActionPreference = "SilentlyContinue"

        return (
            & claude plugin marketplace list 2>&1 |
            Out-String
        )
    }
    finally {

        $ErrorActionPreference = $PreviousErrorActionPreference
    }
}


function Ensure-ClaudeMarketplace {

    param(
        [Parameter(Mandatory)]
        [string]$Name,

        [Parameter(Mandatory)]
        [string]$Source
    )

    $Marketplaces = Get-ClaudeMarketplaceList

    if ($Marketplaces.Contains($Name)) {

        Write-Host "[MARKETPLACE] Updating $Name"

        $ExitCode = Invoke-ClaudeNonFatal `
            -Arguments @(
                "plugin",
                "marketplace",
                "update",
                $Name
            )

        if ($ExitCode -ne 0) {

            Write-Warning "Could not update marketplace: $Name"
        }

        return
    }

    Write-Host "[MARKETPLACE] Adding $Name"

    $ExitCode = Invoke-ClaudeNonFatal `
        -Arguments @(
            "plugin",
            "marketplace",
            "add",
            $Source
        )

    if ($ExitCode -ne 0) {

        throw "Could not add Claude marketplace: $Name"
    }
}


function Has-ClaudePlugin {

    param(
        [Parameter(Mandatory)]
        [string]$Plugin
    )

    $PreviousErrorActionPreference = $ErrorActionPreference

    try {

        $ErrorActionPreference = "SilentlyContinue"

        $Output = (
            & claude plugin list 2>&1 |
            Out-String
        )

        return $Output.Contains($Plugin)
    }
    finally {

        $ErrorActionPreference = $PreviousErrorActionPreference
    }
}


function Ensure-ClaudePlugin {

    param(
        [Parameter(Mandatory)]
        [string]$Plugin
    )

    if (Has-ClaudePlugin $Plugin) {

        Write-Host "[OK] $Plugin"
        return
    }

    Write-Host "[INSTALL PLUGIN] $Plugin"

    $ExitCode = Invoke-ClaudeNonFatal `
        -Arguments @(
            "plugin",
            "install",
            $Plugin
        )

    if ($ExitCode -ne 0) {

        Write-Warning "Plugin installation failed: $Plugin"
    }
}


function Has-Mcp {

    param(
        [Parameter(Mandatory)]
        [string]$Name
    )

    $ExitCode = Invoke-ClaudeNonFatal `
        -Arguments @(
            "mcp",
            "get",
            $Name
        ) `
        -Quiet

    return ($ExitCode -eq 0)
}


function Add-RequiredMcp {

    param(
        [Parameter(Mandatory)]
        [string]$Name,

        [Parameter(Mandatory)]
        [string[]]$Arguments
    )

    if (Has-Mcp $Name) {

        Write-Host "[OK] MCP $Name"
        return
    }

    Write-Host "[MCP] $Name"

    $ExitCode = Invoke-ClaudeNonFatal `
        -Arguments $Arguments

    if ($ExitCode -ne 0) {

        throw "Could not configure MCP server: $Name"
    }
}


# ============================================================
# START
# ============================================================

Write-Host ""
Write-Host "=============================================="
Write-Host " DMACO DEVELOPMENT ENVIRONMENT BOOTSTRAP"
Write-Host "=============================================="
Write-Host ""


# ============================================================
# WINGET
# ============================================================

if (-not (Has-Command "winget")) {

    throw "winget is required."
}


# ============================================================
# DIRECTORIES
# ============================================================

New-Item `
    -ItemType Directory `
    -Force `
    -Path $ClaudeHome |
    Out-Null

New-Item `
    -ItemType Directory `
    -Force `
    -Path $ToolsHome |
    Out-Null


# ============================================================
# BASE TOOLS
# ============================================================

Ensure-WingetPackage `
    "Git.Git" `
    "git"

Ensure-WingetPackage `
    "GitHub.cli" `
    "gh"

Ensure-WingetPackage `
    "OpenJS.NodeJS.LTS" `
    "node"

Ensure-WingetPackage `
    "Python.Python.3.12" `
    "python"

Ensure-WingetPackage `
    "astral-sh.uv" `
    "uv"

Ensure-WingetPackage `
    "Amazon.AWSCLI" `
    "aws"

Refresh-Path


# ============================================================
# CLAUDE CODE
# ============================================================

if (-not (Has-Command "claude")) {

    Write-Host "[INSTALL] Claude Code"

    $Installer = "$env:TEMP\claude-install.ps1"

    Invoke-WebRequest `
        "https://claude.ai/install.ps1" `
        -OutFile $Installer

    powershell `
        -ExecutionPolicy Bypass `
        -File $Installer

    if ($LASTEXITCODE -ne 0) {

        throw "Claude Code installer failed."
    }

    Refresh-Path
}


if (-not (Has-Command "claude")) {

    throw "Claude Code installation failed."
}


Write-Host "[OK] $(claude --version)"


# ============================================================
# CODEX CLI
# ============================================================

Write-Host "[INSTALL/UPDATE] Codex CLI $CodexVersion"

npm install `
    -g `
    "@openai/codex@$CodexVersion"

if ($LASTEXITCODE -ne 0) {

    throw "Codex CLI installation failed."
}

Refresh-Path


if (-not (Has-Command "codex")) {

    throw "Codex installation failed."
}


Write-Host "[OK] $(codex --version)"


# ============================================================
# GLOBAL CLAUDE CONFIGURATION
# ============================================================

$RepoClaudeFile = "$Repo\claude\CLAUDE.md"

if (-not (Test-Path $RepoClaudeFile)) {

    throw "Repository CLAUDE.md not found: $RepoClaudeFile"
}


Write-Host "[CONFIG] Global CLAUDE.md"

Copy-Item `
    $RepoClaudeFile `
    "$ClaudeHome\CLAUDE.md" `
    -Force


$RepoRules  = "$Repo\claude\rules"
$LocalRules = "$ClaudeHome\rules"


New-Item `
    -ItemType Directory `
    -Force `
    -Path $LocalRules |
    Out-Null


if (Test-Path $RepoRules) {

    Get-ChildItem `
        $LocalRules `
        -Force `
        -ErrorAction SilentlyContinue |
        Remove-Item `
            -Force `
            -Recurse

    Copy-Item `
        "$RepoRules\*" `
        $LocalRules `
        -Force `
        -Recurse
}


# ============================================================
# GITHUB MCP SERVER
# ============================================================

$GitHubMcpDir = "$ToolsHome\github-mcp-server"

$GitHubMcpExe = Join-Path `
    $GitHubMcpDir `
    "github-mcp-server.exe"


$InstallGitHubMcp = $true


if (Test-Path $GitHubMcpExe) {

    $Hash = (
        Get-FileHash `
            $GitHubMcpExe `
            -Algorithm SHA256
    ).Hash

    if ($Hash -eq $GitHubMcpExpectedHash) {

        $InstallGitHubMcp = $false

        Write-Host "[OK] GitHub MCP $GitHubMcpVersion"
    }
    else {

        Write-Warning "Existing GitHub MCP hash differs from reference version."

        Write-Host "[INFO] Existing SHA256: $Hash"
        Write-Host "[INFO] Expected SHA256: $GitHubMcpExpectedHash"
    }
}


if ($InstallGitHubMcp) {

    Write-Host "[INSTALL] GitHub MCP $GitHubMcpVersion"

    New-Item `
        -ItemType Directory `
        -Force `
        -Path $GitHubMcpDir |
        Out-Null


    $Download = "$env:TEMP\github-mcp-download"


    Remove-Item `
        $Download `
        -Recurse `
        -Force `
        -ErrorAction SilentlyContinue


    New-Item `
        -ItemType Directory `
        -Force `
        -Path $Download |
        Out-Null


    gh release download `
        "v$GitHubMcpVersion" `
        --repo github/github-mcp-server `
        --pattern "*Windows*x86_64*.zip" `
        --dir $Download


    if ($LASTEXITCODE -ne 0) {

        throw "GitHub MCP download failed."
    }


    $Zip = Get-ChildItem `
        $Download `
        -Filter "*.zip" |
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

            Copy-Item `
                $Found.FullName `
                $GitHubMcpExe `
                -Force
        }
    }


    if (-not (Test-Path $GitHubMcpExe)) {

        throw "GitHub MCP executable not found after extraction."
    }


    $Hash = (
        Get-FileHash `
            $GitHubMcpExe `
            -Algorithm SHA256
    ).Hash


    if ($Hash -ne $GitHubMcpExpectedHash) {

        throw "GitHub MCP SHA256 validation failed. Found: $Hash"
    }
}


# ============================================================
# CODEX MCP WRAPPER
# ============================================================

$CodexMcpDir = "$env:USERPROFILE\codex-cli-mcp-tool"


if (-not (Test-Path "$CodexMcpDir\.git")) {

    Write-Host "[INSTALL] Codex CLI MCP wrapper"

    git clone `
        https://github.com/Mr-Tomahawk/codex-cli-mcp-tool `
        $CodexMcpDir


    if ($LASTEXITCODE -ne 0) {

        throw "Could not clone Codex CLI MCP wrapper."
    }
}


Write-Host "[CONFIG] Codex CLI MCP commit $CodexMcpCommit"


git -C $CodexMcpDir fetch origin


if ($LASTEXITCODE -ne 0) {

    throw "Codex MCP git fetch failed."
}


git -C $CodexMcpDir checkout $CodexMcpCommit


if ($LASTEXITCODE -ne 0) {

    throw "Could not checkout Codex MCP reference commit."
}


Push-Location $CodexMcpDir

try {

    npm ci

    if ($LASTEXITCODE -ne 0) {

        throw "npm ci failed for Codex MCP."
    }


    npm run build

    if ($LASTEXITCODE -ne 0) {

        throw "Codex MCP build failed."
    }
}
finally {

    Pop-Location
}


if (-not (Test-Path "$CodexMcpDir\dist\index.js")) {

    throw "Codex MCP build artifact was not found."
}


# ============================================================
# CLAUDE PLUGIN MARKETPLACES
# ============================================================

Ensure-ClaudeMarketplace `
    -Name "caveman" `
    -Source "JuliusBrussee/caveman"


Ensure-ClaudeMarketplace `
    -Name "claude-plugins-official" `
    -Source "anthropics/claude-plugins-official"


# ============================================================
# CLAUDE PLUGINS
# ============================================================

$Plugins = @(

    "caveman@caveman",

    "claude-md-management@claude-plugins-official",

    "code-simplifier@claude-plugins-official",

    "security-guidance@claude-plugins-official",

    "superpowers@claude-plugins-official"
)


foreach ($Plugin in $Plugins) {

    Ensure-ClaudePlugin $Plugin
}


# ============================================================
# CAVEMAN SKILLS FOR CODEX
# ============================================================

Write-Host "[SKILLS] Caveman -> Codex"


npx -y skills@latest add `
    JuliusBrussee/caveman `
    --skill "*" `
    --global `
    --agent codex `
    --yes `
    --copy


if ($LASTEXITCODE -ne 0) {

    Write-Warning "Caveman Codex skills installation returned an error."
}


# ============================================================
# MCP - CONTEXT7
# ============================================================

Add-RequiredMcp `
    -Name "context7" `
    -Arguments @(

        "mcp",
        "add",

        "--transport",
        "http",

        "--scope",
        "user",

        "context7",

        "https://mcp.context7.com/mcp"
    )


# ============================================================
# MCP - GITHUB
# ============================================================

Add-RequiredMcp `
    -Name "github" `
    -Arguments @(

        "mcp",
        "add",

        "--scope",
        "user",

        "github",

        "--",

        $GitHubMcpExe,

        "--read-only",

        "--toolsets",
        "repos,issues,pull_requests,actions,code_security",

        "stdio",

        "--oauth-scopes",
        "repo,read:org"
    )


# ============================================================
# MCP - CODEX CLI
# ============================================================

Add-RequiredMcp `
    -Name "codex-cli" `
    -Arguments @(

        "mcp",
        "add",

        "--scope",
        "user",

        "codex-cli",

        "--",

        "cmd",
        "/c",
        "node",
        "$CodexMcpDir\dist\index.js"
    )


# ============================================================
# MCP - GEMINI CLI
# ============================================================

Add-RequiredMcp `
    -Name "gemini-cli" `
    -Arguments @(

        "mcp",
        "add",

        "--scope",
        "user",

        "gemini-cli",

        "--",

        "npx",
        "-y",
        "gemini-mcp-tool"
    )


# ============================================================
# MCP - PLAYWRIGHT
# ============================================================

Add-RequiredMcp `
    -Name "playwright" `
    -Arguments @(

        "mcp",
        "add",

        "--scope",
        "user",

        "playwright",

        "--",

        "npx",
        "-y",
        "@playwright/mcp@latest"
    )


# ============================================================
# DIGITALOCEAN TOKEN
# ============================================================

$DigitalOceanToken = [Environment]::GetEnvironmentVariable(
    "DIGITALOCEAN_API_TOKEN",
    "Process"
)


if ([string]::IsNullOrWhiteSpace($DigitalOceanToken)) {

    $DigitalOceanToken = [Environment]::GetEnvironmentVariable(
        "DIGITALOCEAN_API_TOKEN",
        "User"
    )


    if (-not [string]::IsNullOrWhiteSpace($DigitalOceanToken)) {

        $env:DIGITALOCEAN_API_TOKEN = $DigitalOceanToken

        Write-Host "[OK] DigitalOcean token loaded from Windows user environment."
    }
}


# ============================================================
# MCP - DIGITALOCEAN
# ============================================================

if ([string]::IsNullOrWhiteSpace($DigitalOceanToken)) {

    Write-Host ""
    Write-Warning "DIGITALOCEAN_API_TOKEN is not configured."
    Write-Warning "DigitalOcean infrastructure MCP will be skipped."
    Write-Warning "Run scripts\configure-secrets.ps1 and execute bootstrap again."
    Write-Host ""
}
else {

    if (Has-Mcp "digitalocean") {

        Write-Host "[OK] MCP digitalocean"
    }
    else {

        Write-Host "[MCP] digitalocean"

        #
        # IMPORTANT:
        #
        # We intentionally DO NOT use:
        #
        #   -e DIGITALOCEAN_API_TOKEN=<token>
        #
        # here because we do not want the token value written
        # into the declarative MCP configuration.
        #
        # The MCP process inherits DIGITALOCEAN_API_TOKEN from
        # the Windows user environment.
        #

        $ExitCode = Invoke-ClaudeNonFatal `
            -Arguments @(

                "mcp",
                "add",

                "--scope",
                "user",

                "digitalocean",

                "--",

                "npx",
                "-y",
                "@digitalocean/mcp",

                "--services",
                $DigitalOceanServices
            )


        if ($ExitCode -ne 0) {

            throw "Could not configure DigitalOcean MCP."
        }
    }
}


# ============================================================
# MCP - DIGITALOCEAN DOCUMENTATION
# ============================================================

if (-not (Has-Mcp "digitalocean-docs")) {

    Write-Host "[MCP] digitalocean-docs"

    $ExitCode = Invoke-ClaudeNonFatal `
        -Arguments @(

            "mcp",
            "add",

            "--transport",
            "http",

            "--scope",
            "user",

            "digitalocean-docs",

            "https://docs.mcp.digitalocean.com/mcp"
        )


    if ($ExitCode -ne 0) {

        Write-Warning "Could not configure DigitalOcean documentation MCP."
    }
}
else {

    Write-Host "[OK] MCP digitalocean-docs"
}


# ============================================================
# AWS MCP
# ============================================================

Write-Host ""
Write-Host "[INFO] AWS MCP intentionally skipped."
Write-Host "[INFO] Reference machine currently reports MCP error -32602."
Write-Host ""


# ============================================================
# VERSION WARNINGS
# ============================================================

$NodeCurrent = (
    node --version |
    Out-String
).Trim()


if ($NodeCurrent -notmatch "^v24\.") {

    Write-Warning "Reference environment uses Node 24.x. Current: $NodeCurrent"
}


$PythonCurrent = (
    python --version 2>&1 |
    Out-String
).Trim()


if ($PythonCurrent -notmatch "^Python 3\.12\.") {

    Write-Warning "Reference environment uses Python 3.12.x. Current: $PythonCurrent"
}


# ============================================================
# VALIDATION
# ============================================================

Write-Host ""
Write-Host "=============================================="
Write-Host " VALIDATION"
Write-Host "=============================================="


Write-Host ""
Write-Host "Claude"
claude --version


Write-Host ""
Write-Host "Codex"
codex --version


Write-Host ""
Write-Host "Node"
node --version


Write-Host ""
Write-Host "NPM"
npm --version


Write-Host ""
Write-Host "Python"
python --version


Write-Host ""
Write-Host "uv"
uv --version


Write-Host ""
Write-Host "AWS CLI"
aws --version


Write-Host ""
Write-Host "Git"
git --version


Write-Host ""
Write-Host "GitHub CLI"
gh --version |
    Select-Object -First 1


Write-Host ""
Write-Host "GitHub MCP"

& $GitHubMcpExe --version


Write-Host ""
Write-Host "Claude plugins"

claude plugin list


Write-Host ""
Write-Host "MCP servers"

claude mcp list


Write-Host ""
Write-Host "Codex global skills"

npx -y skills@latest ls -g -a codex


Write-Host ""
Write-Host "=============================================="
Write-Host " BOOTSTRAP COMPLETE"
Write-Host "=============================================="
Write-Host ""

Write-Host "Claude authentication may still be required."
Write-Host ""

Write-Host "Run:"
Write-Host ""
Write-Host "    claude"
Write-Host ""
Write-Host "and authenticate if necessary."
Write-Host ""