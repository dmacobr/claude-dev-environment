Set-StrictMode -Version Latest
$ErrorActionPreference = "Continue"

$Repo = Split-Path $PSScriptRoot -Parent

$ClaudeFile = Join-Path $env:USERPROFILE ".claude\CLAUDE.md"
$RepoClaude = Join-Path $Repo "claude\CLAUDE.md"

$GitHubMcp = Join-Path $env:USERPROFILE "Tools\github-mcp-server\github-mcp-server.exe"
$CodexMcp = Join-Path $env:USERPROFILE "codex-cli-mcp-tool"
$CodexMcpEntry = Join-Path $CodexMcp "dist\index.js"

$script:StartedAt = Get-Date
$script:Healthy = 0
$script:Warnings = 0
$script:Failures = 0

function Get-TimePrefix {
    $Elapsed = (Get-Date) - $script:StartedAt

    return (
        "[{0}] [+{1}]" -f
        (Get-Date -Format "yyyy-MM-dd HH:mm:ss"),
        $Elapsed.ToString("hh\:mm\:ss")
    )
}

function Write-Doctor {
    param(
        [Parameter(Mandatory)][string]$State,
        [Parameter(Mandatory)][string]$Message
    )

    Write-Host (
        "{0} [{1}] {2}" -f
        (Get-TimePrefix),
        $State,
        $Message
    )

    switch ($State) {
        "HEALTHY" { $script:Healthy++ }
        "WARN"    { $script:Warnings++ }
        "FAILED"  { $script:Failures++ }
    }
}

function Write-Section {
    param([Parameter(Mandatory)][string]$Title)

    Write-Host ""
    Write-Host "========================================"
    Write-Host ("{0} {1}" -f (Get-TimePrefix), $Title)
    Write-Host "========================================"
    Write-Host ""
}

function Invoke-Capture {
    param(
        [Parameter(Mandatory)][string]$Command,
        [string[]]$Arguments = @()
    )

    if (-not (Get-Command $Command -ErrorAction SilentlyContinue)) {
        return [PSCustomObject]@{
            ExitCode = 127
            Output = ""
        }
    }

    $OutFile = [System.IO.Path]::GetTempFileName()
    $ErrFile = [System.IO.Path]::GetTempFileName()

    try {
        & $Command @Arguments 1> $OutFile 2> $ErrFile

        $ExitCode = $LASTEXITCODE

        if ($null -eq $ExitCode) {
            $ExitCode = 0
        }

        $StdOut = [System.IO.File]::ReadAllText($OutFile)
        $StdErr = [System.IO.File]::ReadAllText($ErrFile)

        $Output = @(
            $StdOut,
            $StdErr
        ) |
        Where-Object {
            -not [string]::IsNullOrWhiteSpace($_)
        }

        return [PSCustomObject]@{
            ExitCode = [int]$ExitCode
            Output = (($Output -join [Environment]::NewLine).Trim())
        }
    }
    catch {
        return [PSCustomObject]@{
            ExitCode = 1
            Output = $_.Exception.Message
        }
    }
    finally {
        Remove-Item $OutFile -Force -ErrorAction SilentlyContinue
        Remove-Item $ErrFile -Force -ErrorAction SilentlyContinue
    }
}

function Get-FirstLine {
    param([string]$Text)

    if ([string]::IsNullOrWhiteSpace($Text)) {
        return ""
    }

    return (
        $Text -split "`r?`n" |
        ForEach-Object { $_.Trim() } |
        Where-Object { -not [string]::IsNullOrWhiteSpace($_) } |
        Select-Object -First 1
    )
}

function Show-Command {
    param(
        [Parameter(Mandatory)][string]$Name,
        [string[]]$Arguments = @("--version")
    )

    $Command = Get-Command $Name -ErrorAction SilentlyContinue

    if (-not $Command) {
        Write-Doctor "FAILED" ("{0}: MISSING" -f $Name)
        return
    }

    $Result = Invoke-Capture `
        -Command $Name `
        -Arguments $Arguments

    if ($Result.ExitCode -ne 0) {
        Write-Doctor "FAILED" (
            "{0}: health check failed with exit code {1}" -f
            $Name,
            $Result.ExitCode
        )
        return
    }

    $Version = Get-FirstLine $Result.Output

    Write-Doctor "HEALTHY" (
        "{0}: {1}" -f
        $Name,
        $Version
    )

    if (-not [string]::IsNullOrWhiteSpace([string]$Command.Source)) {
        Write-Host (
            "{0}          Path: {1}" -f
            (Get-TimePrefix),
            $Command.Source
        )
    }
}

function Show-Obsidian {
    # Obsidian is optional (used by the follow-up project
    # universal-ai-agent-memory-bridge). It is not on PATH when installed
    # via winget, so it is checked by file path, not by command name -
    # a missing Obsidian is a WARN, never a FAILED.
    $Candidates = @(
        (Join-Path $env:LOCALAPPDATA "Programs\Obsidian\Obsidian.exe"),
        (Join-Path $env:ProgramFiles "Obsidian\Obsidian.exe")
    )

    $ExePath = $Candidates | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1

    if (-not $ExePath) {
        Write-Doctor "WARN" "Obsidian: not found (optional, used by universal-ai-agent-memory-bridge)"
        return
    }

    $ProductVersion = [string](Get-Item -LiteralPath $ExePath).VersionInfo.ProductVersion
    Write-Doctor "HEALTHY" ("Obsidian: {0}" -f $ProductVersion)
    Write-Host ("{0}          Path: {1}" -f (Get-TimePrefix), $ExePath)
}

function Test-JsonFile {
    param([Parameter(Mandatory)][string]$Path)

    if (-not (Test-Path $Path)) {
        Write-Doctor "FAILED" ("JSON missing: {0}" -f $Path)
        return
    }

    try {
        Get-Content $Path -Raw | ConvertFrom-Json | Out-Null
        Write-Doctor "HEALTHY" ("Valid JSON: {0}" -f (Split-Path $Path -Leaf))
    }
    catch {
        Write-Doctor "FAILED" (
            "Invalid JSON: {0} - {1}" -f
            (Split-Path $Path -Leaf),
            $_.Exception.Message
        )
    }
}

function Test-PowerShellSyntax {
    param([Parameter(Mandatory)][string]$Path)

    if (-not (Test-Path $Path)) {
        Write-Doctor "FAILED" ("PowerShell file missing: {0}" -f $Path)
        return
    }

    $Tokens = $null
    $Errors = $null

    [System.Management.Automation.Language.Parser]::ParseFile(
        (Resolve-Path $Path),
        [ref]$Tokens,
        [ref]$Errors
    ) | Out-Null

    if ($Errors.Count -eq 0) {
        Write-Doctor "HEALTHY" (
            "PowerShell syntax OK: {0}" -f
            (Split-Path $Path -Leaf)
        )
    }
    else {
        Write-Doctor "FAILED" (
            "PowerShell syntax errors in {0}: {1}" -f
            (Split-Path $Path -Leaf),
            $Errors.Count
        )

        $Errors |
            Select-Object -First 5 |
            ForEach-Object {
                Write-Host (
                    "{0}          {1}" -f
                    (Get-TimePrefix),
                    $_.Message
                )
            }
    }
}

Write-Section "DEVELOPMENT ENVIRONMENT DOCTOR"

Write-Host ("{0} Computer: {1}" -f (Get-TimePrefix), $env:COMPUTERNAME)
Write-Host ("{0} User:     {1}" -f (Get-TimePrefix), $env:USERNAME)

Write-Section "TOOLS"

Show-Command "git" @("--version")
Show-Command "gh" @("--version")
Show-Command "pwsh" @("--version")
Show-Command "node" @("--version")
Show-Command "npm" @("--version")
Show-Command "python" @("--version")
Show-Command "uv" @("--version")
Show-Command "aws" @("--version")
Show-Command "claude" @("--version")
Show-Command "codex" @("--version")
Show-Command "agy" @("--version")
Show-Obsidian

$PythonResult = Invoke-Capture `
    -Command "python" `
    -Arguments @("--version")

if ($PythonResult.ExitCode -eq 0) {
    $PythonVersion = Get-FirstLine $PythonResult.Output

    if ($PythonVersion -notmatch 'Python\s+3\.12\.') {
        Write-Doctor "WARN" (
            "Default python is not Python 3.12: {0}. Bootstrap preserves the existing PATH." -f
            $PythonVersion
        )
    }
}

Write-Section "REPOSITORY FILE INTEGRITY"

Test-PowerShellSyntax (Join-Path $Repo "scripts\bootstrap.ps1")
Test-PowerShellSyntax (Join-Path $Repo "scripts\doctor.ps1")

Test-JsonFile (Join-Path $Repo "manifests\tools.json")
Test-JsonFile (Join-Path $Repo "manifests\versions.json")
Test-JsonFile (Join-Path $Repo "manifests\mcp.json")
Test-JsonFile (Join-Path $Repo "manifests\claude-plugins.json")

Write-Section "GLOBAL CLAUDE.md"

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

    Write-Host ("{0} Local: {1}" -f (Get-TimePrefix), $LocalHash)
    Write-Host ("{0} Repo : {1}" -f (Get-TimePrefix), $RepoHash)

    if ($LocalHash -eq $RepoHash) {
        Write-Doctor "HEALTHY" "Global CLAUDE.md is synchronized"
    }
    else {
        Write-Doctor "WARN" "Global CLAUDE.md differs from repository copy"
    }
}
else {
    Write-Doctor "FAILED" "Global or repository CLAUDE.md is missing"
}

Write-Section "AUTHENTICATION"

if (Get-Command claude -ErrorAction SilentlyContinue) {
    $ClaudeAuth = Invoke-Capture `
        -Command "claude" `
        -Arguments @("auth", "status")

    if ($ClaudeAuth.ExitCode -eq 0) {
        Write-Doctor "HEALTHY" "Claude authentication is valid"
    }
    else {
        Write-Doctor "WARN" "Claude authentication is not confirmed"
    }
}

if (Get-Command codex -ErrorAction SilentlyContinue) {
    $CodexAuth = Invoke-Capture `
        -Command "codex" `
        -Arguments @("login", "status")

    if ($CodexAuth.ExitCode -eq 0) {
        Write-Doctor "HEALTHY" "Codex authentication is valid"
    }
    else {
        Write-Doctor "WARN" "Codex authentication is not confirmed"
    }
}

if (Get-Command agy -ErrorAction SilentlyContinue) {
    Write-Doctor "HEALTHY" "AGY CLI is available"
    Write-Doctor "WARN" "AGY authentication is intentionally not inferred; AGY validates its own keyring at launch"
}

Write-Section "CLAUDE PLUGINS"

if (Get-Command claude -ErrorAction SilentlyContinue) {
    $Plugins = Invoke-Capture `
        -Command "claude" `
        -Arguments @("plugin", "list")

    if ($Plugins.ExitCode -eq 0) {
        Write-Doctor "HEALTHY" "Claude plugin list succeeded"

        if (-not [string]::IsNullOrWhiteSpace($Plugins.Output)) {
            $Plugins.Output -split "`r?`n" |
                ForEach-Object {
                    Write-Host (
                        "{0}          {1}" -f
                        (Get-TimePrefix),
                        $_
                    )
                }
        }
    }
    else {
        Write-Doctor "WARN" "Claude plugin list failed"
    }
}

Write-Section "MCP SERVERS"

if (Get-Command claude -ErrorAction SilentlyContinue) {
    $Mcp = Invoke-Capture `
        -Command "claude" `
        -Arguments @("mcp", "list")

    if ($Mcp.ExitCode -eq 0) {
        Write-Doctor "HEALTHY" "Claude MCP list succeeded"

        if (-not [string]::IsNullOrWhiteSpace($Mcp.Output)) {
            $Mcp.Output -split "`r?`n" |
                ForEach-Object {
                    Write-Host (
                        "{0}          {1}" -f
                        (Get-TimePrefix),
                        $_
                    )
                }
        }
    }
    else {
        Write-Doctor "WARN" "Claude MCP list failed"
    }
}

Write-Section "CODEX GLOBAL SKILLS"

if (Get-Command npx -ErrorAction SilentlyContinue) {
    $Skills = Invoke-Capture `
        -Command "npx" `
        -Arguments @(
            "-y",
            "skills@latest",
            "ls",
            "-g",
            "-a",
            "codex"
        )

    if ($Skills.ExitCode -eq 0) {
        Write-Doctor "HEALTHY" "Codex global skills list succeeded"

        if (-not [string]::IsNullOrWhiteSpace($Skills.Output)) {
            $Skills.Output -split "`r?`n" |
                ForEach-Object {
                    Write-Host (
                        "{0}          {1}" -f
                        (Get-TimePrefix),
                        $_
                    )
                }
        }
    }
    else {
        Write-Doctor "WARN" "Codex global skills list failed"
    }
}

Write-Section "GITHUB MCP"

if (Test-Path $GitHubMcp) {
    $GitHubMcpResult = Invoke-Capture `
        -Command $GitHubMcp `
        -Arguments @("--version")

    if ($GitHubMcpResult.ExitCode -eq 0) {
        Write-Doctor "HEALTHY" (
            "GitHub MCP: {0}" -f
            (Get-FirstLine $GitHubMcpResult.Output)
        )
    }
    else {
        Write-Doctor "FAILED" "GitHub MCP executable failed health check"
    }
}
else {
    Write-Doctor "FAILED" "GitHub MCP executable is missing"
}

Write-Section "CODEX MCP"

if (-not (Test-Path (Join-Path $CodexMcp ".git"))) {
    Write-Doctor "FAILED" "Codex MCP repository is missing"
}
elseif (-not (Test-Path $CodexMcpEntry)) {
    Write-Doctor "FAILED" "Codex MCP build artifact dist\index.js is missing"
}
else {
    $NodeCheck = Invoke-Capture `
        -Command "node" `
        -Arguments @(
            "--check",
            $CodexMcpEntry
        )

    if ($NodeCheck.ExitCode -eq 0) {
        Write-Doctor "HEALTHY" "Codex MCP dist\index.js passed node --check"
    }
    else {
        Write-Doctor "FAILED" "Codex MCP dist\index.js failed node --check"
    }

    $Commit = Invoke-Capture `
        -Command "git" `
        -Arguments @(
            "-C",
            $CodexMcp,
            "rev-parse",
            "HEAD"
        )

    if ($Commit.ExitCode -eq 0) {
        Write-Host (
            "{0}          Commit: {1}" -f
            (Get-TimePrefix),
            (Get-FirstLine $Commit.Output)
        )
    }
}

Write-Section "REPOSITORY"

$RepoStatus = Invoke-Capture `
    -Command "git" `
    -Arguments @(
        "-C",
        $Repo,
        "status",
        "--short",
        "--branch"
    )

if ($RepoStatus.ExitCode -eq 0) {
    if ([string]::IsNullOrWhiteSpace($RepoStatus.Output)) {
        Write-Doctor "HEALTHY" "Repository status is clean"
    }
    else {
        $RepoStatus.Output -split "`r?`n" |
            ForEach-Object {
                Write-Host (
                    "{0}          {1}" -f
                    (Get-TimePrefix),
                    $_
                )
            }

        if ($RepoStatus.Output -match '(?m)^[ MARCUD?!]{1,2}\s') {
            Write-Doctor "WARN" "Repository has uncommitted changes"
        }
        else {
            Write-Doctor "HEALTHY" "Repository status read successfully"
        }
    }
}
else {
    Write-Doctor "FAILED" "Could not read repository Git status"
}

Write-Section "SUMMARY"

Write-Host (
    "{0} Healthy : {1}" -f
    (Get-TimePrefix),
    $script:Healthy
)

Write-Host (
    "{0} Warnings: {1}" -f
    (Get-TimePrefix),
    $script:Warnings
)

Write-Host (
    "{0} Failures: {1}" -f
    (Get-TimePrefix),
    $script:Failures
)

if ($script:Failures -gt 0) {
    Write-Doctor "FAILED" "Environment doctor found one or more failures"
    exit 1
}
elseif ($script:Warnings -gt 0) {
    Write-Doctor "WARN" "Environment is usable but has warnings"
    exit 0
}
else {
    Write-Doctor "HEALTHY" "Environment is healthy"
    exit 0
}
