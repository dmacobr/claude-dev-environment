Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

# Timeline state
$script:BootstrapStartedAt = Get-Date
$script:BootstrapLogPath = $null
$script:TranscriptStarted = $false

# ============================================================
# DMACO DEVELOPMENT ENVIRONMENT BOOTSTRAP
# Version: 7.4 - Obsidian now also gets an update-check/prompt, not just
#                install-if-missing (PowerShell 7 and Obsidian added in 7.3
#                for universal-ai-agent-memory-bridge)
#
# POLICY
#
# Missing:
#   -> install automatically
#
# Existing:
#   -> health-check first
#
# Broken:
#   -> repair/reinstall automatically
#   -> preserve authentication/configuration whenever possible
#   -> validate again
#
# Healthy:
#   -> check for newer version
#
# Newer version available:
#   -> ask S/N before update
#
# Current:
#   -> continue without asking
#
# Installed version newer than published:
#   -> keep it; never downgrade automatically
#
# At the end:
#   -> check/login Claude via browser HTTPS
#   -> check/login Codex via browser HTTPS
#   -> launch AGY last; it uses secure keyring or browser HTTPS login
#
# This script never deliberately deletes authentication tokens,
# sessions, user credentials, ~/.claude, ~/.codex, or the Windows
# Credential Manager.
# ============================================================


# ============================================================
# PATHS / CONSTANTS
# ============================================================

$Repo = Split-Path $PSScriptRoot -Parent

$ClaudeHome = Join-Path $env:USERPROFILE ".claude"
$ToolsHome  = Join-Path $env:USERPROFILE "Tools"

$AgyBin       = Join-Path $env:LOCALAPPDATA "agy\bin"
$NpmGlobalBin = Join-Path $env:APPDATA "npm"

$ClaudePackage = "@anthropic-ai/claude-code"
$ClaudeChannel = "stable"

$CodexPackage = "@openai/codex"
$CodexChannel = "latest"

$ClaudeInstallerUrl = "https://claude.ai/install.ps1"
$CodexInstallerUrl  = "https://chatgpt.com/codex/install.ps1"
$AgyInstallerUrl    = "https://antigravity.google/cli/install.ps1"

$AgyRepository = "google-antigravity/antigravity-cli"

$GitHubMcpRepository = "github/github-mcp-server"

$CodexMcpRepository = "https://github.com/Mr-Tomahawk/codex-cli-mcp-tool"
$CodexMcpApi = "https://api.github.com/repos/Mr-Tomahawk/codex-cli-mcp-tool/commits/main"

$DigitalOceanServices = "droplets,apps,databases,networking,spaces,docs"

# External update checks must never block the bootstrap indefinitely.
$AgentSkillsCheckTimeoutSeconds = 120

$ManagedClaudePlugins = @(
    "caveman@caveman",
    "claude-md-management@claude-plugins-official",
    "code-simplifier@claude-plugins-official",
    "security-guidance@claude-plugins-official",
    "superpowers@claude-plugins-official"
)

$ManagedWingetPackages = @(
    [PSCustomObject]@{
        Name = "Git"
        Id = "Git.Git"
        Command = "git"
        VersionArgs = @("--version")
    },
    [PSCustomObject]@{
        Name = "GitHub CLI"
        Id = "GitHub.cli"
        Command = "gh"
        VersionArgs = @("--version")
    },
    [PSCustomObject]@{
        Name = "Node.js"
        Id = "OpenJS.NodeJS.LTS"
        Command = "node"
        VersionArgs = @("--version")
    },
    [PSCustomObject]@{
        Name = "Python"
        Id = "Python.Python.3.12"
        Command = "python"
        VersionArgs = @("--version")
    },
    [PSCustomObject]@{
        Name = "uv"
        Id = "astral-sh.uv"
        Command = "uv"
        VersionArgs = @("--version")
    },
    [PSCustomObject]@{
        Name = "AWS CLI"
        Id = "Amazon.AWSCLI"
        Command = "aws"
        VersionArgs = @("--version")
    },
    [PSCustomObject]@{
        Name = "PowerShell 7"
        Id = "Microsoft.PowerShell"
        Command = "pwsh"
        VersionArgs = @("--version")
    }
)


# ============================================================
# OUTPUT / TIMELINE HELPERS
#
# Every script-generated event includes:
#   - local date/time down to seconds
#   - elapsed time since bootstrap started
#
# Example:
# [2026-08-21 13:54:10] [+00:02:31] [HEALTHY] Claude Code 2.1.238
#
# A full PowerShell transcript is also persisted under:
# %LOCALAPPDATA%\DMACO\logs
# ============================================================

function Get-LogTimestamp {
    return (Get-Date).ToString("yyyy-MM-dd HH:mm:ss")
}


function Get-ElapsedTimestamp {
    $Elapsed = (Get-Date) - $script:BootstrapStartedAt

    if ($Elapsed.TotalHours -ge 100) {
        return (
            "{0}:{1:00}:{2:00}" -f
            [int][math]::Floor($Elapsed.TotalHours),
            $Elapsed.Minutes,
            $Elapsed.Seconds
        )
    }

    return $Elapsed.ToString("hh\:mm\:ss")
}


function Get-TimelinePrefix {
    return (
        "[{0}] [+{1}]" -f
        (Get-LogTimestamp),
        (Get-ElapsedTimestamp)
    )
}


function Write-LogInfo {
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Message
    )

    if ([string]::IsNullOrEmpty($Message)) {
        Write-Host ""
        return
    }

    Write-Host (
        "{0} {1}" -f
        (Get-TimelinePrefix),
        $Message
    )
}


function Write-LogWarning {
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Message
    )

    Microsoft.PowerShell.Utility\Write-Warning (
        "{0} {1}" -f
        (Get-TimelinePrefix),
        $Message
    )
}


function Write-LogError {
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Message
    )

    Microsoft.PowerShell.Utility\Write-Error (
        "{0} {1}" -f
        (Get-TimelinePrefix),
        $Message
    )
}


function Write-Section {
    param(
        [Parameter(Mandatory)]
        [string]$Title
    )

    Write-Host ""
    Write-Host "=============================================="
    Write-Host (
        "{0} {1}" -f
        (Get-TimelinePrefix),
        $Title
    )
    Write-Host "=============================================="
    Write-Host ""
}


function Write-Status {
    param(
        [Parameter(Mandatory)]
        [string]$State,

        [Parameter(Mandatory)]
        [string]$Message
    )

    Write-Host (
        "{0} [{1}] {2}" -f
        (Get-TimelinePrefix),
        $State,
        $Message
    )
}


function Write-LogBlock {
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Text,

        [string]$State = "OUTPUT"
    )

    if ([string]::IsNullOrWhiteSpace($Text)) {
        return
    }

    foreach ($Line in ($Text -split "`r?`n")) {
        if (-not [string]::IsNullOrWhiteSpace($Line)) {
            Write-Status $State $Line.TrimEnd()
        }
    }
}


function Start-BootstrapTranscript {
    $LogRoot = Join-Path $env:LOCALAPPDATA "DMACO\logs"

    New-Item `
        -ItemType Directory `
        -Force `
        -Path $LogRoot |
        Out-Null

    $script:BootstrapLogPath = Join-Path `
        $LogRoot `
        (
            "bootstrap-{0}.log" -f
            (Get-Date -Format "yyyyMMdd-HHmmss")
        )

    try {
        Start-Transcript `
            -Path $script:BootstrapLogPath `
            -Append `
            -Force |
            Out-Null

        $script:TranscriptStarted = $true

        Write-Status "LOG" (
            "Timeline transcript: {0}" -f
            $script:BootstrapLogPath
        )
    }
    catch {
        $script:TranscriptStarted = $false

        Write-LogWarning (
            "Could not start transcript log: {0}" -f
            $_.Exception.Message
        )
    }
}


function Stop-BootstrapTranscript {
    $TotalElapsed = (Get-Date) - $script:BootstrapStartedAt

    $TotalElapsedText = if ($TotalElapsed.TotalHours -ge 100) {
        "{0}:{1:00}:{2:00}" -f
        [int][math]::Floor($TotalElapsed.TotalHours),
        $TotalElapsed.Minutes,
        $TotalElapsed.Seconds
    }
    else {
        $TotalElapsed.ToString("hh\:mm\:ss")
    }

    Write-Status "TIMELINE" (
        "Total elapsed: {0}" -f
        $TotalElapsedText
    )

    if ($script:TranscriptStarted) {
        Write-Status "LOG" (
            "Transcript saved to: {0}" -f
            $script:BootstrapLogPath
        )

        try {
            Stop-Transcript | Out-Null
        }
        catch {
            # Do not fail bootstrap only because transcript finalization failed.
        }

        $script:TranscriptStarted = $false
    }
}


# ============================================================
# GENERIC HELPERS
# ============================================================

function Refresh-Path {
    $MachinePath = [Environment]::GetEnvironmentVariable("Path", "Machine")
    $UserPath = [Environment]::GetEnvironmentVariable("Path", "User")

    $Parts = @()

    if (-not [string]::IsNullOrWhiteSpace($MachinePath)) {
        $Parts += $MachinePath
    }

    if (-not [string]::IsNullOrWhiteSpace($UserPath)) {
        $Parts += $UserPath
    }

    $Parts += @(
        (Join-Path $env:USERPROFILE ".local\bin"),
        $NpmGlobalBin,
        $AgyBin
    )

    $env:Path = (
        $Parts |
        Where-Object { -not [string]::IsNullOrWhiteSpace($_) } |
        Select-Object -Unique
    ) -join ";"
}


function Has-Command {
    param([Parameter(Mandatory)][string]$Name)

    return $null -ne (Get-Command $Name -ErrorAction SilentlyContinue)
}


function Invoke-CommandCapture {
    param(
        [Parameter(Mandatory)][string]$Command,
        [string[]]$Arguments = @()
    )

    if (-not (Has-Command $Command)) {
        return [PSCustomObject]@{
            ExitCode = 127
            Output   = ""
        }
    }

    $StdOutFile = [System.IO.Path]::GetTempFileName()
    $StdErrFile = [System.IO.Path]::GetTempFileName()

    $Previous = $ErrorActionPreference

    try {
        $ErrorActionPreference = "Continue"

        & $Command @Arguments 1> $StdOutFile 2> $StdErrFile

        $ExitCode = $LASTEXITCODE

        if ($null -eq $ExitCode) {
            $ExitCode = 0
        }

        $StdOut = ""
        $StdErr = ""

        if (Test-Path $StdOutFile) {
            $StdOut = [System.IO.File]::ReadAllText($StdOutFile)
        }

        if (Test-Path $StdErrFile) {
            $StdErr = [System.IO.File]::ReadAllText($StdErrFile)
        }

        $Combined = @(
            $StdOut,
            $StdErr
        ) |
        Where-Object {
            -not [string]::IsNullOrWhiteSpace($_)
        }

        return [PSCustomObject]@{
            ExitCode = [int]$ExitCode
            Output   = (($Combined -join [Environment]::NewLine).Trim())
        }
    }
    catch {
        return [PSCustomObject]@{
            ExitCode = 1
            Output   = $_.Exception.Message
        }
    }
    finally {
        $ErrorActionPreference = $Previous

        Remove-Item $StdOutFile -Force -ErrorAction SilentlyContinue
        Remove-Item $StdErrFile -Force -ErrorAction SilentlyContinue
    }
}



function Stop-ProcessTree {
    param(
        [Parameter(Mandatory)]
        [int]$ProcessId
    )

    $Previous = $ErrorActionPreference

    try {
        $ErrorActionPreference = "Continue"

        if (Get-Process -Id $ProcessId -ErrorAction SilentlyContinue) {
            if (Has-Command "taskkill.exe") {
                & taskkill.exe `
                    /PID $ProcessId `
                    /T `
                    /F `
                    *> $null
            }
            else {
                Stop-Process `
                    -Id $ProcessId `
                    -Force `
                    -ErrorAction SilentlyContinue
            }
        }
    }
    catch {
        # Best effort. Caller validates whether the process is still alive.
    }
    finally {
        $ErrorActionPreference = $Previous
    }
}


function Invoke-CmdCommandWithTimeout {
    param(
        [Parameter(Mandatory)]
        [string]$CommandLine,

        [Parameter(Mandatory)]
        [ValidateRange(1, 86400)]
        [int]$TimeoutSeconds,

        [string]$OperationName = "External command"
    )

    $StdOutFile = [System.IO.Path]::GetTempFileName()
    $StdErrFile = [System.IO.Path]::GetTempFileName()

    $StartedAt = Get-Date
    $Process = $null

    try {
        $Process = Start-Process `
            -FilePath "$env:ComSpec" `
            -ArgumentList @(
                "/d",
                "/s",
                "/c",
                $CommandLine
            ) `
            -NoNewWindow `
            -PassThru `
            -RedirectStandardOutput $StdOutFile `
            -RedirectStandardError $StdErrFile

        $Deadline = (Get-Date).AddSeconds($TimeoutSeconds)

        while (-not $Process.HasExited) {
            if ((Get-Date) -ge $Deadline) {
                Write-Status "TIMEOUT" (
                    "{0} exceeded {1} seconds. Terminating process tree PID {2}..." -f
                    $OperationName,
                    $TimeoutSeconds,
                    $Process.Id
                )

                Stop-ProcessTree -ProcessId $Process.Id

                # Give Windows a short grace period to reap child processes.
                $GraceDeadline = (Get-Date).AddSeconds(5)

                while (
                    -not $Process.HasExited -and
                    (Get-Date) -lt $GraceDeadline
                ) {
                    Start-Sleep -Milliseconds 250
                    $Process.Refresh()
                }

                $StdOut = if (Test-Path $StdOutFile) {
                    [System.IO.File]::ReadAllText($StdOutFile)
                }
                else {
                    ""
                }

                $StdErr = if (Test-Path $StdErrFile) {
                    [System.IO.File]::ReadAllText($StdErrFile)
                }
                else {
                    ""
                }

                $Combined = @(
                    $StdOut,
                    $StdErr
                ) |
                Where-Object {
                    -not [string]::IsNullOrWhiteSpace($_)
                }

                return [PSCustomObject]@{
                    ExitCode = 124
                    Output = (($Combined -join [Environment]::NewLine).Trim())
                    TimedOut = $true
                    ProcessId = $Process.Id
                    Duration = ((Get-Date) - $StartedAt)
                }
            }

            Start-Sleep -Milliseconds 500
            $Process.Refresh()
        }

        # Ensure redirected streams are completely flushed.
        $Process.WaitForExit()

        $StdOut = if (Test-Path $StdOutFile) {
            [System.IO.File]::ReadAllText($StdOutFile)
        }
        else {
            ""
        }

        $StdErr = if (Test-Path $StdErrFile) {
            [System.IO.File]::ReadAllText($StdErrFile)
        }
        else {
            ""
        }

        $Combined = @(
            $StdOut,
            $StdErr
        ) |
        Where-Object {
            -not [string]::IsNullOrWhiteSpace($_)
        }

        return [PSCustomObject]@{
            ExitCode = [int]$Process.ExitCode
            Output = (($Combined -join [Environment]::NewLine).Trim())
            TimedOut = $false
            ProcessId = $Process.Id
            Duration = ((Get-Date) - $StartedAt)
        }
    }
    catch {
        if ($null -ne $Process -and -not $Process.HasExited) {
            Stop-ProcessTree -ProcessId $Process.Id
        }

        return [PSCustomObject]@{
            ExitCode = 1
            Output = $_.Exception.Message
            TimedOut = $false
            ProcessId = if ($null -ne $Process) { $Process.Id } else { $null }
            Duration = ((Get-Date) - $StartedAt)
        }
    }
    finally {
        Remove-Item `
            $StdOutFile `
            -Force `
            -ErrorAction SilentlyContinue

        Remove-Item `
            $StdErrFile `
            -Force `
            -ErrorAction SilentlyContinue
    }
}


function Test-CommandHealth {
    param(
        [Parameter(Mandatory)][string]$Command,
        [string[]]$Arguments = @("--version")
    )

    $Result = Invoke-CommandCapture `
        -Command $Command `
        -Arguments $Arguments

    return ($Result.ExitCode -eq 0)
}


function Get-CommandVersionText {
    param(
        [Parameter(Mandatory)][string]$Command,
        [string[]]$Arguments = @("--version")
    )

    $Result = Invoke-CommandCapture `
        -Command $Command `
        -Arguments $Arguments

    if ($Result.ExitCode -ne 0) {
        return $null
    }

    if ([string]::IsNullOrWhiteSpace($Result.Output)) {
        return $null
    }

    $FirstUsefulLine = (
        $Result.Output -split "`r?`n" |
        ForEach-Object { $_.Trim() } |
        Where-Object { -not [string]::IsNullOrWhiteSpace($_) } |
        Select-Object -First 1
    )

    return $FirstUsefulLine
}


function Get-SemVerFromText {
    param([string]$Text)

    if ([string]::IsNullOrWhiteSpace($Text)) {
        return $null
    }

    if ($Text -match '(\d+\.\d+\.\d+(?:\.\d+)?)') {
        return $Matches[1]
    }

    return $null
}


function Test-NewerVersion {
    param(
        [string]$Current,
        [string]$Available
    )

    if (
        [string]::IsNullOrWhiteSpace($Current) -or
        [string]::IsNullOrWhiteSpace($Available)
    ) {
        return $false
    }

    if ($Current -eq $Available) {
        return $false
    }

    try {
        return ([version]$Available -gt [version]$Current)
    }
    catch {
        return ($Current -ne $Available)
    }
}


function Confirm-Update {
    param(
        [Parameter(Mandatory)][string]$Tool,
        [Parameter(Mandatory)][string]$Current,
        [Parameter(Mandatory)][string]$Available
    )

    Write-Host ""
    Write-Host "=============================================="
    Write-Host (
        "{0} UPDATE AVAILABLE" -f
        (Get-TimelinePrefix)
    )
    Write-Host "=============================================="
    Write-Host ""

    Write-LogInfo ("Tool      : {0}" -f $Tool)
    Write-LogInfo ("Installed : {0}" -f $Current)
    Write-LogInfo ("Available : {0}" -f $Available)
    Write-Host ""

    do {
        $Answer = Read-Host (
            "{0} Update {1}? [S/N]" -f
            (Get-TimelinePrefix),
            $Tool
        )

        $Answer = $Answer.Trim().ToLower()
    }
    while (
        $Answer -notin @(
            "s", "sim", "y", "yes",
            "n", "nao", "não", "no"
        )
    )

    $Decision = if ($Answer -in @("s", "sim", "y", "yes")) {
        "ACCEPTED"
    }
    else {
        "DECLINED"
    }

    Write-Status "DECISION" (
        "{0} update: {1}" -f
        $Tool,
        $Decision
    )

    return ($Answer -in @("s", "sim", "y", "yes"))
}



function Confirm-YesNo {
    param(
        [Parameter(Mandatory)]
        [string]$Question,

        [bool]$DefaultNo = $true
    )

    do {
        $Suffix = if ($DefaultNo) { "[S/N]" } else { "[S/N]" }

        $Answer = Read-Host (
            "{0} {1} {2}" -f
            (Get-TimelinePrefix),
            $Question,
            $Suffix
        )

        $Answer = $Answer.Trim().ToLower()
    }
    while (
        $Answer -notin @(
            "s", "sim", "y", "yes",
            "n", "nao", "não", "no"
        )
    )

    $Accepted = (
        $Answer -in @(
            "s", "sim", "y", "yes"
        )
    )

    $DecisionText = if ($Accepted) {
        "YES"
    }
    else {
        "NO"
    }

    Write-Status "DECISION" (
        "{0}: {1}" -f
        $Question,
        $DecisionText
    )

    return $Accepted
}


function Get-NpmDistTagVersion {
    param(
        [Parameter(Mandatory)][string]$Package,
        [Parameter(Mandatory)][string]$Tag
    )

    if (-not (Has-Command "npm")) {
        return $null
    }

    $Previous = $ErrorActionPreference

    try {
        $ErrorActionPreference = "Continue"

        $Result = (
            npm view $Package ("dist-tags.{0}" -f $Tag) 2>$null |
            Out-String
        ).Trim()

        if ($LASTEXITCODE -ne 0) {
            return $null
        }

        return Get-SemVerFromText $Result
    }
    catch {
        return $null
    }
    finally {
        $ErrorActionPreference = $Previous
    }
}


function Invoke-ClaudeNonFatal {
    param(
        [Parameter(Mandatory)][string[]]$Arguments,
        [switch]$Quiet
    )

    $Previous = $ErrorActionPreference

    try {
        $ErrorActionPreference = "Continue"

        if ($Quiet) {
            & claude @Arguments *> $null
        }
        else {
            & claude @Arguments
        }

        return [int]$LASTEXITCODE
    }
    catch {
        return 1
    }
    finally {
        $ErrorActionPreference = $Previous
    }
}


function Get-GitHubApiJson {
    param([Parameter(Mandatory)][string]$Uri)

    try {
        return Invoke-RestMethod `
            -Uri $Uri `
            -Headers @{ "User-Agent" = "dmaco-development-bootstrap" } `
            -TimeoutSec 30
    }
    catch {
        return $null
    }
}


# ============================================================
# BASE TOOLS: INSTALL / HEALTH / REPAIR / UPDATE
# ============================================================

function Install-WingetComponent {
    param(
        [Parameter(Mandatory)]$Component,
        [switch]$Force
    )

    $Args = @(
        "install",
        "--id", $Component.Id,
        "-e",
        "--source", "winget",
        "--accept-package-agreements",
        "--accept-source-agreements"
    )

    if ($Force) {
        $Args += "--force"
    }

    & winget @Args

    if ($LASTEXITCODE -ne 0) {
        throw ("Could not install/repair {0}." -f $Component.Name)
    }

    Refresh-Path
}


function Ensure-BaseComponent {
    param([Parameter(Mandatory)]$Component)

    if (-not (Has-Command $Component.Command)) {
        Write-Status "INSTALL" $Component.Name

        Install-WingetComponent -Component $Component

        if (-not (
            Test-CommandHealth `
                -Command $Component.Command `
                -Arguments $Component.VersionArgs
        )) {
            throw ("{0} installation completed but health check failed." -f $Component.Name)
        }

        Write-Status "HEALTHY" $Component.Name
        return
    }

    if (-not (
        Test-CommandHealth `
            -Command $Component.Command `
            -Arguments $Component.VersionArgs
    )) {
        Write-Status "BROKEN" ("{0} failed health check" -f $Component.Name)
        Write-Status "REPAIR" $Component.Name

        Install-WingetComponent -Component $Component -Force

        if (-not (
            Test-CommandHealth `
                -Command $Component.Command `
                -Arguments $Component.VersionArgs
        )) {
            throw ("{0} repair failed." -f $Component.Name)
        }

        Write-Status "REPAIRED" $Component.Name
        return
    }

    $VersionText = Get-CommandVersionText `
        -Command $Component.Command `
        -Arguments $Component.VersionArgs

    $ResolvedCommand = Get-Command `
        $Component.Command `
        -ErrorAction SilentlyContinue

    $ResolvedPath = ""

    if ($ResolvedCommand) {
        $ResolvedPath = [string]$ResolvedCommand.Source
    }

    Write-Status "HEALTHY" ("{0} - {1}" -f $Component.Name, $VersionText)

    if (-not [string]::IsNullOrWhiteSpace($ResolvedPath)) {
        Write-LogInfo ("Path: {0}" -f $ResolvedPath)
    }
}


# Obsidian is an OPTIONAL component. It is not a managed base tool because:
#   - its winget-installed exe is not added to PATH, so Has-Command/
#     Ensure-BaseComponent cannot detect or health-check it;
#   - "Obsidian.exe --version" does not print a version (requires the CLI
#     interface to be enabled manually in Settings, which this bootstrap
#     will not flip automatically).
# It exists only so a fresh machine has what the follow-up project
# universal-ai-agent-memory-bridge needs for its Obsidian vault (Etapa 5).
# A failure here only warns; it never fails the bootstrap.
function Get-ObsidianExePath {
    $Candidates = @(
        (Join-Path $env:LOCALAPPDATA "Programs\Obsidian\Obsidian.exe"),
        (Join-Path $env:ProgramFiles "Obsidian\Obsidian.exe")
    )

    foreach ($Candidate in $Candidates) {
        if (Test-Path -LiteralPath $Candidate -PathType Leaf) {
            return $Candidate
        }
    }

    return $null
}

function Ensure-Obsidian {
    Write-Status "CHECK" "Obsidian (optional - used by universal-ai-agent-memory-bridge)"

    try {
        $ExePath = Get-ObsidianExePath

        if (-not $ExePath) {
            Write-Status "INSTALL" "Obsidian"

            Install-WingetComponent -Component (
                [PSCustomObject]@{ Name = "Obsidian"; Id = "Obsidian.Obsidian" }
            )

            $ExePath = Get-ObsidianExePath
        }

        if (-not $ExePath) {
            Write-LogWarning "Obsidian installation could not be confirmed. Install it manually if you plan to use universal-ai-agent-memory-bridge's Obsidian vault."
            return
        }

        $ProductVersion = [string](Get-Item -LiteralPath $ExePath).VersionInfo.ProductVersion

        Write-Status "HEALTHY" ("Obsidian - {0}" -f $ProductVersion)
        Write-LogInfo ("Path: {0}" -f $ExePath)
    }
    catch {
        Write-LogWarning (
            "Obsidian check/install failed, continuing (optional component): {0}" -f
            $_.Exception.Message
        )
    }
}


function Get-WingetUpgradeCatalog {
    $Previous = $ErrorActionPreference

    try {
        $ErrorActionPreference = "Continue"

        return (
            winget upgrade `
                --source winget `
                --accept-source-agreements `
                2>&1 |
            Out-String
        )
    }
    catch {
        return ""
    }
    finally {
        $ErrorActionPreference = $Previous
    }
}


function Get-WingetUpgradeInfo {
    param(
        [Parameter(Mandatory)][string]$Catalog,
        [Parameter(Mandatory)][string]$Id
    )

    if ([string]::IsNullOrWhiteSpace($Catalog)) {
        return $null
    }

    $Lines = $Catalog -split "`r?`n"

    $SeparatorIndex = -1
    $Columns = $null

    for ($i = 0; $i -lt $Lines.Count; $i++) {
        $Matches = [regex]::Matches($Lines[$i], '-{2,}')

        if ($Matches.Count -ge 4) {
            $SeparatorIndex = $i
            $Columns = $Matches
            break
        }
    }

    if ($SeparatorIndex -lt 0 -or $null -eq $Columns) {
        return $null
    }

    for ($i = $SeparatorIndex + 1; $i -lt $Lines.Count; $i++) {
        $Line = $Lines[$i]

        if ([string]::IsNullOrWhiteSpace($Line)) {
            continue
        }

        $Fields = @()

        for ($c = 0; $c -lt $Columns.Count; $c++) {
            $Start = $Columns[$c].Index

            if ($c -lt ($Columns.Count - 1)) {
                $End = $Columns[$c + 1].Index
                $Length = $End - $Start
            }
            else {
                $Length = $Line.Length - $Start
            }

            if ($Start -ge $Line.Length) {
                $Fields += ""
                continue
            }

            if (($Start + $Length) -gt $Line.Length) {
                $Length = $Line.Length - $Start
            }

            $Fields += $Line.Substring($Start, $Length).Trim()
        }

        # WinGet upgrade table normally has:
        # Name | Id | Version | Available | Source
        if ($Fields.Count -ge 4 -and $Fields[1] -eq $Id) {
            return [PSCustomObject]@{
                Current   = $Fields[2]
                Available = $Fields[3]
            }
        }
    }

    return $null
}


function Offer-WingetUpdate {
    param(
        [Parameter(Mandatory)]$Component,
        [Parameter(Mandatory)][string]$Catalog
    )

    $Info = Get-WingetUpgradeInfo `
        -Catalog $Catalog `
        -Id $Component.Id

    if (-not $Info) {
        Write-Status "CURRENT" $Component.Name
        return
    }

    if (-not (
        Confirm-Update `
            -Tool $Component.Name `
            -Current $Info.Current `
            -Available $Info.Available
    )) {
        Write-Status "KEEP" $Component.Name
        return
    }

    Write-Status "UPDATE" $Component.Name

    winget upgrade `
        --id $Component.Id `
        -e `
        --source winget `
        --accept-package-agreements `
        --accept-source-agreements

    if ($LASTEXITCODE -ne 0) {
        Write-LogWarning ("Could not update {0}." -f $Component.Name)
        return
    }

    Refresh-Path

    if (-not (
        Test-CommandHealth `
            -Command $Component.Command `
            -Arguments $Component.VersionArgs
    )) {
        Write-LogWarning ("{0} became unhealthy after update. Attempting repair." -f $Component.Name)

        Install-WingetComponent -Component $Component -Force
    }

    if (-not (
        Test-CommandHealth `
            -Command $Component.Command `
            -Arguments $Component.VersionArgs
    )) {
        throw ("{0} is unhealthy after update/repair." -f $Component.Name)
    }

    Write-Status "UPDATED" $Component.Name
}


# Obsidian variant of Offer-WingetUpdate: same catalog/prompt logic, but the
# post-update health check is by file path + ProductVersion (see
# Ensure-Obsidian above for why - no PATH command, no usable --version).
# Non-fatal: optional component, a failure here only warns.
function Offer-ObsidianUpdate {
    param([Parameter(Mandatory)][string]$Catalog)

    try {
        if (-not (Get-ObsidianExePath)) {
            return
        }

        $Info = Get-WingetUpgradeInfo `
            -Catalog $Catalog `
            -Id "Obsidian.Obsidian"

        if (-not $Info) {
            Write-Status "CURRENT" "Obsidian"
            return
        }

        if (-not (
            Confirm-Update `
                -Tool "Obsidian" `
                -Current $Info.Current `
                -Available $Info.Available
        )) {
            Write-Status "KEEP" "Obsidian"
            return
        }

        Write-Status "UPDATE" "Obsidian"

        winget upgrade `
            --id "Obsidian.Obsidian" `
            -e `
            --source winget `
            --accept-package-agreements `
            --accept-source-agreements

        if ($LASTEXITCODE -ne 0) {
            Write-LogWarning "Could not update Obsidian."
            return
        }

        $ExePath = Get-ObsidianExePath

        if (-not $ExePath) {
            Write-LogWarning "Obsidian was not found after update."
            return
        }

        $ProductVersion = [string](Get-Item -LiteralPath $ExePath).VersionInfo.ProductVersion
        Write-Status "UPDATED" ("Obsidian - {0}" -f $ProductVersion)
    }
    catch {
        Write-LogWarning (
            "Obsidian update check failed, continuing (optional component): {0}" -f
            $_.Exception.Message
        )
    }
}


# ============================================================
# CLAUDE CODE: INSTALL / HEALTH / REPAIR / UPDATE
# ============================================================

function Ensure-ClaudeUpdatePolicy {
    New-Item -ItemType Directory -Force -Path $ClaudeHome | Out-Null

    $SettingsPath = Join-Path $ClaudeHome "settings.json"

    if (Test-Path $SettingsPath) {
        try {
            $Raw = Get-Content $SettingsPath -Raw

            if ([string]::IsNullOrWhiteSpace($Raw)) {
                $Settings = [PSCustomObject]@{}
            }
            else {
                $Settings = $Raw | ConvertFrom-Json
            }
        }
        catch {
            Write-LogWarning ("Could not parse {0}. Existing settings were preserved." -f $SettingsPath)
            return
        }
    }
    else {
        $Settings = [PSCustomObject]@{}
    }

    if ($null -eq $Settings.PSObject.Properties["autoUpdatesChannel"]) {
        $Settings | Add-Member NoteProperty "autoUpdatesChannel" "stable"
    }
    else {
        $Settings.autoUpdatesChannel = "stable"
    }

    if ($null -eq $Settings.PSObject.Properties["env"]) {
        $Settings | Add-Member NoteProperty "env" ([PSCustomObject]@{})
    }

    if ($null -eq $Settings.env.PSObject.Properties["DISABLE_AUTOUPDATER"]) {
        $Settings.env | Add-Member NoteProperty "DISABLE_AUTOUPDATER" "1"
    }
    else {
        $Settings.env.DISABLE_AUTOUPDATER = "1"
    }

    $Settings |
        ConvertTo-Json -Depth 50 |
        Set-Content $SettingsPath -Encoding UTF8

    Write-Status "CONFIG" "Claude stable channel; bootstrap controls updates"
}


function Install-ClaudeStable {
    Write-Status "INSTALL" "Claude Code stable"

    $Installer = Invoke-RestMethod $ClaudeInstallerUrl

    & ([scriptblock]::Create($Installer)) stable

    Refresh-Path
}


function Repair-Claude {
    Write-Status "REPAIR" "Claude Code"

    $Installer = Invoke-RestMethod $ClaudeInstallerUrl

    & ([scriptblock]::Create($Installer)) stable

    Refresh-Path

    if (-not (
        Test-CommandHealth `
            -Command "claude" `
            -Arguments @("--version")
    )) {
        throw "Claude Code repair failed."
    }

    Write-Status "REPAIRED" (
        Get-CommandVersionText `
            -Command "claude" `
            -Arguments @("--version")
    )
}


function Get-ClaudeVersion {
    return Get-SemVerFromText (
        Get-CommandVersionText `
            -Command "claude" `
            -Arguments @("--version")
    )
}


function Ensure-Claude {
    Ensure-ClaudeUpdatePolicy

    if (-not (Has-Command "claude")) {
        Install-ClaudeStable

        if (-not (
            Test-CommandHealth `
                -Command "claude" `
                -Arguments @("--version")
        )) {
            Repair-Claude
        }
    }
    elseif (-not (
        Test-CommandHealth `
            -Command "claude" `
            -Arguments @("--version")
    )) {
        Write-Status "BROKEN" "Claude Code"
        Repair-Claude
    }

    $Current = Get-ClaudeVersion

    if ([string]::IsNullOrWhiteSpace($Current)) {
        $RawClaudeVersion = Get-CommandVersionText `
            -Command "claude" `
            -Arguments @("--version")

        Write-LogWarning "Claude Code passed health check, but its version could not be parsed."
        Write-LogInfo ("Raw Claude version output: {0}" -f $RawClaudeVersion)
        Write-Status "KEEP" "Claude Code; update check skipped for this run."
        return
    }

    Write-Status "HEALTHY" ("Claude Code {0}" -f $Current)

    $Available = Get-NpmDistTagVersion `
        -Package $ClaudePackage `
        -Tag $ClaudeChannel

    if ([string]::IsNullOrWhiteSpace($Available)) {
        Write-LogWarning "Could not determine Claude stable version. Keeping current installation."
        return
    }

    if ($Current -eq $Available) {
        Write-Status "CURRENT" ("Claude Code {0}" -f $Current)
        return
    }

    if (-not (
        Test-NewerVersion `
            -Current $Current `
            -Available $Available
    )) {
        Write-Status "KEEP" ("Claude Code {0}; stable is {1}" -f $Current, $Available)
        return
    }

    if (-not (
        Confirm-Update `
            -Tool "Claude Code" `
            -Current $Current `
            -Available $Available
    )) {
        Write-Status "KEEP" ("Claude Code {0}" -f $Current)
        return
    }

    Write-Status "UPDATE" ("Claude Code {0} -> {1}" -f $Current, $Available)

    $ExitCode = Invoke-ClaudeNonFatal -Arguments @("update")

    if ($ExitCode -ne 0) {
        Write-LogWarning "Claude update failed. Running repair installer."
        Repair-Claude
    }

    if (-not (
        Test-CommandHealth `
            -Command "claude" `
            -Arguments @("--version")
    )) {
        Repair-Claude
    }

    Write-Status "UPDATED" (
        Get-CommandVersionText `
            -Command "claude" `
            -Arguments @("--version")
    )
}


# ============================================================
# CODEX: INSTALL / HEALTH / REPAIR / UPDATE
# ============================================================

function Get-CodexVersion {
    return Get-SemVerFromText (
        Get-CommandVersionText `
            -Command "codex" `
            -Arguments @("--version")
    )
}


function Test-CodexNpmInstallation {
    if (-not (Has-Command "npm")) {
        return $false
    }

    $Previous = $ErrorActionPreference

    try {
        $ErrorActionPreference = "Continue"

        npm list -g "@openai/codex" --depth=0 *> $null

        return ($LASTEXITCODE -eq 0)
    }
    catch {
        return $false
    }
    finally {
        $ErrorActionPreference = $Previous
    }
}


function Install-Codex {
    Write-Status "INSTALL" "Codex CLI latest stable"

    npm install -g "@openai/codex@latest"

    if ($LASTEXITCODE -ne 0) {
        throw "Codex CLI installation failed."
    }

    Refresh-Path
}


function Invoke-CodexStandaloneInstaller {
    $Installer = Invoke-RestMethod $CodexInstallerUrl

    & ([scriptblock]::Create($Installer))

    Refresh-Path
}


function Repair-Codex {
    Write-Status "REPAIR" "Codex CLI"

    if (Test-CodexNpmInstallation) {
        npm install -g "@openai/codex@latest" --force

        if ($LASTEXITCODE -ne 0) {
            throw "Codex npm repair failed."
        }
    }
    else {
        Invoke-CodexStandaloneInstaller
    }

    Refresh-Path

    if (-not (
        Test-CommandHealth `
            -Command "codex" `
            -Arguments @("--version")
    )) {
        throw "Codex CLI repair failed."
    }

    Write-Status "REPAIRED" (
        Get-CommandVersionText `
            -Command "codex" `
            -Arguments @("--version")
    )
}


function Ensure-Codex {
    if (-not (Has-Command "codex")) {
        Install-Codex

        if (-not (
            Test-CommandHealth `
                -Command "codex" `
                -Arguments @("--version")
        )) {
            Repair-Codex
        }
    }
    elseif (-not (
        Test-CommandHealth `
            -Command "codex" `
            -Arguments @("--version")
    )) {
        Write-Status "BROKEN" "Codex CLI"
        Repair-Codex
    }

    $Current = Get-CodexVersion

    if ([string]::IsNullOrWhiteSpace($Current)) {
        $RawCodexVersion = Get-CommandVersionText `
            -Command "codex" `
            -Arguments @("--version")

        Write-LogWarning "Codex passed health check, but its version could not be parsed."
        Write-LogInfo ("Raw Codex version output: {0}" -f $RawCodexVersion)
        Write-Status "KEEP" "Codex CLI; update check skipped for this run."
        return
    }

    Write-Status "HEALTHY" ("Codex CLI {0}" -f $Current)

    $Available = Get-NpmDistTagVersion `
        -Package $CodexPackage `
        -Tag $CodexChannel

    if ([string]::IsNullOrWhiteSpace($Available)) {
        Write-LogWarning "Could not determine latest Codex version. Keeping current installation."
        return
    }

    if ($Current -eq $Available) {
        Write-Status "CURRENT" ("Codex CLI {0}" -f $Current)
        return
    }

    if (-not (
        Test-NewerVersion `
            -Current $Current `
            -Available $Available
    )) {
        Write-Status "KEEP" ("Codex CLI {0}; latest is {1}" -f $Current, $Available)
        return
    }

    if (-not (
        Confirm-Update `
            -Tool "Codex CLI" `
            -Current $Current `
            -Available $Available
    )) {
        Write-Status "KEEP" ("Codex CLI {0}" -f $Current)
        return
    }

    Write-Status "UPDATE" ("Codex CLI {0} -> {1}" -f $Current, $Available)

    if (Test-CodexNpmInstallation) {
        npm install -g "@openai/codex@latest"

        if ($LASTEXITCODE -ne 0) {
            Write-LogWarning "Codex npm update failed. Attempting repair."
            Repair-Codex
        }
    }
    else {
        Invoke-CodexStandaloneInstaller
    }

    Refresh-Path

    if (-not (
        Test-CommandHealth `
            -Command "codex" `
            -Arguments @("--version")
    )) {
        Repair-Codex
    }

    Write-Status "UPDATED" (
        Get-CommandVersionText `
            -Command "codex" `
            -Arguments @("--version")
    )
}


# ============================================================
# GOOGLE ANTIGRAVITY / AGY
# ============================================================

function Get-AgyVersion {
    return Get-SemVerFromText (
        Get-CommandVersionText `
            -Command "agy" `
            -Arguments @("--version")
    )
}


function Get-AgyLatestVersion {
    $Release = Get-GitHubApiJson `
        -Uri ("https://api.github.com/repos/{0}/releases/latest" -f $AgyRepository)

    if (-not $Release) {
        return $null
    }

    return Get-SemVerFromText ([string]$Release.tag_name)
}


function Install-Agy {
    Write-Status "INSTALL" "Google Antigravity CLI (AGY)"

    $Installer = Invoke-RestMethod $AgyInstallerUrl

    & ([scriptblock]::Create($Installer))

    Refresh-Path
}


function Repair-Agy {
    Write-Status "REPAIR" "Google Antigravity CLI (AGY)"

    $Installer = Invoke-RestMethod $AgyInstallerUrl

    & ([scriptblock]::Create($Installer))

    Refresh-Path

    if (-not (
        Test-CommandHealth `
            -Command "agy" `
            -Arguments @("--version")
    )) {
        throw "AGY repair failed."
    }

    Write-Status "REPAIRED" (
        Get-CommandVersionText `
            -Command "agy" `
            -Arguments @("--version")
    )
}


function Ensure-Agy {
    # Prevent background auto-update. Bootstrap controls approval.
    [Environment]::SetEnvironmentVariable(
        "AGY_CLI_DISABLE_AUTO_UPDATE",
        "true",
        "User"
    )

    $env:AGY_CLI_DISABLE_AUTO_UPDATE = "true"

    if (-not (Has-Command "agy")) {
        Install-Agy

        if (-not (
            Test-CommandHealth `
                -Command "agy" `
                -Arguments @("--version")
        )) {
            Repair-Agy
        }
    }
    elseif (-not (
        Test-CommandHealth `
            -Command "agy" `
            -Arguments @("--version")
    )) {
        Write-Status "BROKEN" "AGY"
        Repair-Agy
    }

    $Current = Get-AgyVersion

    if ([string]::IsNullOrWhiteSpace($Current)) {
        $RawAgyVersion = Get-CommandVersionText `
            -Command "agy" `
            -Arguments @("--version")

        Write-LogWarning "AGY passed health check, but its version could not be parsed."
        Write-LogInfo ("Raw AGY version output: {0}" -f $RawAgyVersion)
        Write-Status "KEEP" "AGY; update check skipped for this run."
        return
    }

    Write-Status "HEALTHY" ("AGY {0}" -f $Current)

    $Available = Get-AgyLatestVersion

    if ([string]::IsNullOrWhiteSpace($Available)) {
        Write-LogWarning "Could not determine latest AGY release. Keeping current installation."
        return
    }

    if ($Current -eq $Available) {
        Write-Status "CURRENT" ("AGY {0}" -f $Current)
        return
    }

    if (-not (
        Test-NewerVersion `
            -Current $Current `
            -Available $Available
    )) {
        Write-Status "KEEP" ("AGY {0}; latest is {1}" -f $Current, $Available)
        return
    }

    if (-not (
        Confirm-Update `
            -Tool "Google Antigravity CLI (AGY)" `
            -Current $Current `
            -Available $Available
    )) {
        Write-Status "KEEP" ("AGY {0}" -f $Current)
        return
    }

    Write-Status "UPDATE" ("AGY {0} -> {1}" -f $Current, $Available)

    # Official installer is also the supported upgrade path.
    $Installer = Invoke-RestMethod $AgyInstallerUrl
    & ([scriptblock]::Create($Installer))

    Refresh-Path

    if (-not (
        Test-CommandHealth `
            -Command "agy" `
            -Arguments @("--version")
    )) {
        Repair-Agy
    }

    Write-Status "UPDATED" (
        Get-CommandVersionText `
            -Command "agy" `
            -Arguments @("--version")
    )
}


# ============================================================
# GLOBAL CLAUDE CONFIGURATION
# ============================================================

function Sync-ClaudeGlobalConfig {
    $SourceClaude = Join-Path $Repo "claude\CLAUDE.md"

    if (-not (Test-Path $SourceClaude)) {
        throw ("Repository CLAUDE.md not found: {0}" -f $SourceClaude)
    }

    New-Item -ItemType Directory -Force -Path $ClaudeHome | Out-Null

    Copy-Item `
        $SourceClaude `
        (Join-Path $ClaudeHome "CLAUDE.md") `
        -Force

    Write-Status "CONFIG" "Global CLAUDE.md synchronized"

    $SourceRules = Join-Path $Repo "claude\rules"
    $TargetRules = Join-Path $ClaudeHome "rules"

    if (Test-Path $SourceRules) {
        New-Item -ItemType Directory -Force -Path $TargetRules | Out-Null

        Get-ChildItem `
            $TargetRules `
            -Force `
            -ErrorAction SilentlyContinue |
            Remove-Item -Recurse -Force

        Copy-Item `
            (Join-Path $SourceRules "*") `
            $TargetRules `
            -Recurse `
            -Force

        Write-Status "CONFIG" "Claude global rules synchronized"
    }
}


# ============================================================
# GITHUB MCP SERVER
# ============================================================

function Get-GitHubMcpCurrentVersion {
    param([Parameter(Mandatory)][string]$Exe)

    if (-not (Test-Path $Exe)) {
        return $null
    }

    $Output = (& $Exe --version 2>&1 | Out-String)

    return Get-SemVerFromText $Output
}


function Get-GitHubMcpLatestRelease {
    return Get-GitHubApiJson `
        -Uri ("https://api.github.com/repos/{0}/releases/latest" -f $GitHubMcpRepository)
}


function Install-GitHubMcpRelease {
    param(
        [Parameter(Mandatory)]$Release,
        [Parameter(Mandatory)][string]$TargetExe
    )

    $Architecture = [System.Runtime.InteropServices.RuntimeInformation]::OSArchitecture.ToString()

    if ($Architecture -eq "Arm64") {
        $ArchitectureRegex = '(?i)(arm64|aarch64)'
    }
    else {
        $ArchitectureRegex = '(?i)(x86_64|amd64)'
    }

    $Asset = (
        $Release.assets |
        Where-Object {
            $_.name -match '(?i)windows' -and
            $_.name -match $ArchitectureRegex -and
            $_.name -match '(?i)\.zip$'
        } |
        Select-Object -First 1
    )

    if (-not $Asset) {
        throw "Could not find GitHub MCP Windows release asset."
    }

    $TempDir = Join-Path $env:TEMP "github-mcp-bootstrap"

    Remove-Item `
        $TempDir `
        -Force `
        -Recurse `
        -ErrorAction SilentlyContinue

    New-Item -ItemType Directory -Force -Path $TempDir | Out-Null

    $Zip = Join-Path $TempDir "github-mcp.zip"

    Invoke-WebRequest `
        -Uri $Asset.browser_download_url `
        -OutFile $Zip

    $Extract = Join-Path $TempDir "extract"

    Expand-Archive $Zip $Extract -Force

    $Exe = (
        Get-ChildItem `
            $Extract `
            -Filter "github-mcp-server.exe" `
            -Recurse |
            Select-Object -First 1
    )

    if (-not $Exe) {
        throw "github-mcp-server.exe not found after extraction."
    }

    New-Item `
        -ItemType Directory `
        -Force `
        -Path (Split-Path $TargetExe -Parent) |
        Out-Null

    Copy-Item $Exe.FullName $TargetExe -Force

    Remove-Item `
        $TempDir `
        -Force `
        -Recurse `
        -ErrorAction SilentlyContinue
}


function Test-GitHubMcpHealth {
    param([Parameter(Mandatory)][string]$Exe)

    if (-not (Test-Path $Exe)) {
        return $false
    }

    $Previous = $ErrorActionPreference

    try {
        $ErrorActionPreference = "Continue"

        & $Exe --version *> $null

        return ($LASTEXITCODE -eq 0)
    }
    catch {
        return $false
    }
    finally {
        $ErrorActionPreference = $Previous
    }
}


function Repair-GitHubMcp {
    param([Parameter(Mandatory)][string]$Exe)

    Write-Status "REPAIR" "GitHub MCP Server"

    $Release = Get-GitHubMcpLatestRelease

    if (-not $Release) {
        throw "Could not retrieve GitHub MCP release for repair."
    }

    Install-GitHubMcpRelease `
        -Release $Release `
        -TargetExe $Exe

    if (-not (Test-GitHubMcpHealth -Exe $Exe)) {
        throw "GitHub MCP repair failed."
    }

    Write-Status "REPAIRED" ("GitHub MCP {0}" -f (Get-GitHubMcpCurrentVersion $Exe))
}


function Ensure-GitHubMcpServer {
    $Directory = Join-Path $ToolsHome "github-mcp-server"
    $Exe = Join-Path $Directory "github-mcp-server.exe"

    if (-not (Test-Path $Exe)) {
        Write-Status "INSTALL" "GitHub MCP Server"

        $Release = Get-GitHubMcpLatestRelease

        if (-not $Release) {
            throw "Could not determine GitHub MCP latest release."
        }

        Install-GitHubMcpRelease `
            -Release $Release `
            -TargetExe $Exe
    }

    if (-not (Test-GitHubMcpHealth -Exe $Exe)) {
        Write-Status "BROKEN" "GitHub MCP Server"
        Repair-GitHubMcp -Exe $Exe
    }

    $Current = Get-GitHubMcpCurrentVersion $Exe

    Write-Status "HEALTHY" ("GitHub MCP {0}" -f $Current)

    $Release = Get-GitHubMcpLatestRelease

    if (-not $Release) {
        Write-LogWarning "Could not check GitHub MCP latest release."
        return $Exe
    }

    $Available = Get-SemVerFromText ([string]$Release.tag_name)

    if ([string]::IsNullOrWhiteSpace($Available)) {
        return $Exe
    }

    if ($Current -eq $Available) {
        Write-Status "CURRENT" ("GitHub MCP {0}" -f $Current)
        return $Exe
    }

    if (-not (
        Test-NewerVersion `
            -Current $Current `
            -Available $Available
    )) {
        Write-Status "KEEP" ("GitHub MCP {0}" -f $Current)
        return $Exe
    }

    if (-not (
        Confirm-Update `
            -Tool "GitHub MCP Server" `
            -Current $Current `
            -Available $Available
    )) {
        Write-Status "KEEP" "GitHub MCP Server"
        return $Exe
    }

    Install-GitHubMcpRelease `
        -Release $Release `
        -TargetExe $Exe

    if (-not (Test-GitHubMcpHealth -Exe $Exe)) {
        Repair-GitHubMcp -Exe $Exe
    }

    Write-Status "UPDATED" ("GitHub MCP {0}" -f (Get-GitHubMcpCurrentVersion $Exe))

    return $Exe
}


# ============================================================
# CODEX CLI MCP WRAPPER
# ============================================================

function Get-CodexMcpLatestCommit {
    $Result = Get-GitHubApiJson -Uri $CodexMcpApi

    if (-not $Result) {
        return $null
    }

    return [string]$Result.sha
}


function Test-CodexMcpHealth {
    param([Parameter(Mandatory)][string]$Directory)

    if (-not (Test-Path (Join-Path $Directory ".git"))) {
        return $false
    }

    $Entry = Join-Path $Directory "dist\index.js"

    if (-not (Test-Path $Entry)) {
        return $false
    }

    if (-not (Has-Command "node")) {
        return $false
    }

    $Previous = $ErrorActionPreference

    try {
        $ErrorActionPreference = "Continue"

        node --check $Entry *> $null

        return ($LASTEXITCODE -eq 0)
    }
    catch {
        return $false
    }
    finally {
        $ErrorActionPreference = $Previous
    }
}


function Build-CodexMcp {
    param([Parameter(Mandatory)][string]$Directory)

    Push-Location $Directory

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
}


function Repair-CodexMcp {
    param([Parameter(Mandatory)][string]$Directory)

    Write-Status "REPAIR" "Codex CLI MCP wrapper"

    if (Test-Path (Join-Path $Directory ".git")) {
        $FetchResult = Invoke-CommandCapture `
            -Command "git" `
            -Arguments @(
                "-C",
                $Directory,
                "fetch",
                "origin"
            )

        if ($FetchResult.ExitCode -ne 0) {
            throw ("Codex MCP fetch failed during repair. {0}" -f $FetchResult.Output)
        }

        $ResetResult = Invoke-CommandCapture `
            -Command "git" `
            -Arguments @(
                "-C",
                $Directory,
                "reset",
                "--hard",
                "origin/main"
            )

        if ($ResetResult.ExitCode -ne 0) {
            throw ("Codex MCP reset failed during repair. {0}" -f $ResetResult.Output)
        }
    }
    else {
        if (Test-Path $Directory) {
            $Backup = "{0}-broken-{1}" -f $Directory, (Get-Date -Format "yyyyMMdd-HHmmss")
            Move-Item $Directory $Backup

            Write-LogWarning ("Broken Codex MCP directory backed up to {0}" -f $Backup)
        }

        $CloneResult = Invoke-CommandCapture `
            -Command "git" `
            -Arguments @(
                "clone",
                $CodexMcpRepository,
                $Directory
            )

        if ($CloneResult.ExitCode -ne 0) {
            throw ("Could not clone Codex MCP during repair. {0}" -f $CloneResult.Output)
        }
    }

    Build-CodexMcp -Directory $Directory

    if (-not (Test-CodexMcpHealth -Directory $Directory)) {
        throw "Codex MCP repair failed."
    }

    Write-Status "REPAIRED" "Codex CLI MCP wrapper"
}


function Ensure-CodexMcpWrapper {
    $Directory = Join-Path $env:USERPROFILE "codex-cli-mcp-tool"

    if (-not (Test-Path (Join-Path $Directory ".git"))) {
        if (Test-Path $Directory) {
            $Backup = "{0}-prebootstrap-{1}" -f $Directory, (Get-Date -Format "yyyyMMdd-HHmmss")
            Move-Item $Directory $Backup

            Write-LogWarning ("Existing non-Git Codex MCP directory moved to {0}" -f $Backup)
        }

        Write-Status "INSTALL" "Codex CLI MCP wrapper"

        $CloneResult = Invoke-CommandCapture `
            -Command "git" `
            -Arguments @(
                "clone",
                $CodexMcpRepository,
                $Directory
            )

        if ($CloneResult.ExitCode -ne 0) {
            throw ("Could not clone Codex MCP wrapper. {0}" -f $CloneResult.Output)
        }

        Build-CodexMcp -Directory $Directory
    }

    if (-not (Test-CodexMcpHealth -Directory $Directory)) {
        Write-Status "BROKEN" "Codex CLI MCP wrapper"
        Repair-CodexMcp -Directory $Directory
    }

    $CurrentResult = Invoke-CommandCapture `
        -Command "git" `
        -Arguments @(
            "-C",
            $Directory,
            "rev-parse",
            "HEAD"
        )

    if ($CurrentResult.ExitCode -ne 0) {
        throw ("Could not determine Codex MCP current commit. {0}" -f $CurrentResult.Output)
    }

    $Current = $CurrentResult.Output.Trim()

    Write-Status "HEALTHY" ("Codex MCP {0}" -f $Current.Substring(0, 8))

    $Available = Get-CodexMcpLatestCommit

    if ([string]::IsNullOrWhiteSpace($Available)) {
        Write-LogWarning "Could not check Codex MCP upstream commit."
        return $Directory
    }

    if ($Current -eq $Available) {
        Write-Status "CURRENT" "Codex CLI MCP wrapper"
        return $Directory
    }

    if (-not (
        Confirm-Update `
            -Tool "Codex CLI MCP wrapper" `
            -Current $Current.Substring(0, 8) `
            -Available $Available.Substring(0, 8)
    )) {
        Write-Status "KEEP" "Codex CLI MCP wrapper"
        return $Directory
    }

    $FetchResult = Invoke-CommandCapture `
        -Command "git" `
        -Arguments @(
            "-C",
            $Directory,
            "fetch",
            "origin"
        )

    if ($FetchResult.ExitCode -ne 0) {
        Write-LogWarning ("Could not fetch Codex MCP update. {0}" -f $FetchResult.Output)
        return $Directory
    }

    $ResetResult = Invoke-CommandCapture `
        -Command "git" `
        -Arguments @(
            "-C",
            $Directory,
            "reset",
            "--hard",
            $Available
        )

    if ($ResetResult.ExitCode -ne 0) {
        Write-LogWarning ("Could not switch Codex MCP to new commit. {0}" -f $ResetResult.Output)
        return $Directory
    }

    Build-CodexMcp -Directory $Directory

    if (-not (Test-CodexMcpHealth -Directory $Directory)) {
        Repair-CodexMcp -Directory $Directory
    }

    Write-Status "UPDATED" "Codex CLI MCP wrapper"

    return $Directory
}


# ============================================================
# CLAUDE MARKETPLACES
# ============================================================

function Get-ClaudeMarketplaceList {
    $Previous = $ErrorActionPreference

    try {
        $ErrorActionPreference = "Continue"

        return (
            claude plugin marketplace list 2>&1 |
            Out-String
        )
    }
    catch {
        return ""
    }
    finally {
        $ErrorActionPreference = $Previous
    }
}


function Ensure-ClaudeMarketplace {
    param(
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][string]$Source
    )

    $List = Get-ClaudeMarketplaceList

    if (-not $List.Contains($Name)) {
        Write-Status "INSTALL" ("Marketplace {0}" -f $Name)

        $Code = Invoke-ClaudeNonFatal `
            -Arguments @(
                "plugin",
                "marketplace",
                "add",
                $Source
            )

        if ($Code -ne 0) {
            throw ("Could not add marketplace {0}." -f $Name)
        }

        Write-Status "INSTALLED" ("Marketplace {0}" -f $Name)
    }
    else {
        Write-Status "FOUND" ("Marketplace {0}" -f $Name)
    }
}


function Refresh-ClaudeMarketplaces {
    Write-Status "CHECK" "Refreshing Claude marketplace catalogs"

    # Updating all marketplaces at once is intentional.
    # Claude skips seed-managed/read-only marketplaces while refreshing
    # writable marketplaces, instead of failing on each seed entry.
    $Code = Invoke-ClaudeNonFatal `
        -Arguments @(
            "plugin",
            "marketplace",
            "update"
        )

    if ($Code -ne 0) {
        Write-LogWarning "Claude marketplace refresh returned an error. Installed plugins will still be checked."
        return
    }

    Write-Status "CURRENT" "Claude marketplace catalogs"
}


# ============================================================
# CLAUDE PLUGINS
# ============================================================

function Get-JsonProperty {
    param(
        $Object,
        [string[]]$Names
    )

    if (-not $Object) {
        return $null
    }

    foreach ($Name in $Names) {
        $Property = $Object.PSObject.Properties[$Name]

        if (
            $null -ne $Property -and
            $null -ne $Property.Value
        ) {
            return [string]$Property.Value
        }
    }

    return $null
}


function Get-PluginIdentity {
    param($Plugin)

    $Id = Get-JsonProperty `
        -Object $Plugin `
        -Names @("id", "pluginId", "fullName")

    if ($Id) {
        return $Id
    }

    $Name = Get-JsonProperty `
        -Object $Plugin `
        -Names @("name", "pluginName")

    $Marketplace = Get-JsonProperty `
        -Object $Plugin `
        -Names @("marketplaceName", "marketplace")

    if ($Name -and $Name.Contains("@")) {
        return $Name
    }

    if ($Name -and $Marketplace) {
        return ("{0}@{1}" -f $Name, $Marketplace)
    }

    return $Name
}


function Get-ClaudePluginCatalog {
    $Temp = [System.IO.Path]::GetTempFileName()
    $Previous = $ErrorActionPreference

    try {
        $ErrorActionPreference = "Continue"

        & claude `
            plugin `
            list `
            --json `
            --available `
            1> $Temp `
            2> $null

        if ($LASTEXITCODE -ne 0) {
            return $null
        }

        $Raw = Get-Content $Temp -Raw

        return $Raw | ConvertFrom-Json
    }
    catch {
        return $null
    }
    finally {
        $ErrorActionPreference = $Previous

        Remove-Item `
            $Temp `
            -Force `
            -ErrorAction SilentlyContinue
    }
}


function Find-Plugin {
    param(
        $Collection,
        [string]$PluginId
    )

    foreach ($Entry in @($Collection)) {
        $Identity = Get-PluginIdentity -Plugin $Entry

        if ($Identity -eq $PluginId) {
            return $Entry
        }
    }

    return $null
}


function Test-ClaudePluginHealth {
    param([Parameter(Mandatory)][string]$PluginId)

    $Previous = $ErrorActionPreference

    try {
        $ErrorActionPreference = "Continue"

        claude plugin details $PluginId *> $null

        return ($LASTEXITCODE -eq 0)
    }
    catch {
        return $false
    }
    finally {
        $ErrorActionPreference = $Previous
    }
}


function Repair-ClaudePlugin {
    param([Parameter(Mandatory)][string]$PluginId)

    Write-Status "REPAIR" ("Plugin {0}" -f $PluginId)

    $Code = Invoke-ClaudeNonFatal `
        -Arguments @(
            "plugin",
            "uninstall",
            $PluginId,
            "--scope",
            "user"
        )

    # Uninstall failure is non-fatal; install may still repair it.
    $Code = Invoke-ClaudeNonFatal `
        -Arguments @(
            "plugin",
            "install",
            $PluginId,
            "--scope",
            "user"
        )

    if ($Code -ne 0) {
        throw ("Could not repair plugin {0}." -f $PluginId)
    }

    if (-not (Test-ClaudePluginHealth -PluginId $PluginId)) {
        throw ("Plugin {0} remains unhealthy after repair." -f $PluginId)
    }

    Write-Status "REPAIRED" ("Plugin {0}" -f $PluginId)
}


function Ensure-ClaudePlugins {
    $Catalog = Get-ClaudePluginCatalog

    foreach ($PluginId in $ManagedClaudePlugins) {
        if (-not $Catalog) {
            $Text = (
                claude plugin list 2>&1 |
                Out-String
            )

            if (-not $Text.Contains($PluginId)) {
                Write-Status "INSTALL" ("Plugin {0}" -f $PluginId)

                $Code = Invoke-ClaudeNonFatal `
                    -Arguments @(
                        "plugin",
                        "install",
                        $PluginId,
                        "--scope",
                        "user"
                    )

                if ($Code -ne 0) {
                    Write-LogWarning ("Could not install plugin {0}." -f $PluginId)
                    continue
                }
            }

            if (-not (Test-ClaudePluginHealth -PluginId $PluginId)) {
                Repair-ClaudePlugin -PluginId $PluginId
            }
            else {
                Write-Status "HEALTHY" ("Plugin {0}" -f $PluginId)
            }

            continue
        }

        $Installed = Find-Plugin `
            -Collection $Catalog.installed `
            -PluginId $PluginId

        $Available = Find-Plugin `
            -Collection $Catalog.available `
            -PluginId $PluginId

        if (-not $Installed) {
            Write-Status "INSTALL" ("Plugin {0}" -f $PluginId)

            $Code = Invoke-ClaudeNonFatal `
                -Arguments @(
                    "plugin",
                    "install",
                    $PluginId,
                    "--scope",
                    "user"
                )

            if ($Code -ne 0) {
                Write-LogWarning ("Could not install plugin {0}." -f $PluginId)
                continue
            }

            if (-not (Test-ClaudePluginHealth -PluginId $PluginId)) {
                Repair-ClaudePlugin -PluginId $PluginId
            }

            continue
        }

        if (-not (Test-ClaudePluginHealth -PluginId $PluginId)) {
            Write-Status "BROKEN" ("Plugin {0}" -f $PluginId)
            Repair-ClaudePlugin -PluginId $PluginId
        }
        else {
            Write-Status "HEALTHY" ("Plugin {0}" -f $PluginId)
        }

        $InstalledVersion = Get-JsonProperty `
            -Object $Installed `
            -Names @("version", "installedVersion")

        if (-not $Available) {
            Write-Status "CURRENT" ("Plugin {0}" -f $PluginId)
            continue
        }

        $AvailableVersion = Get-JsonProperty `
            -Object $Available `
            -Names @("version", "latestVersion")

        if (
            -not $InstalledVersion -or
            -not $AvailableVersion -or
            $InstalledVersion -eq $AvailableVersion
        ) {
            Write-Status "CURRENT" ("Plugin {0}" -f $PluginId)
            continue
        }

        if (-not (
            Test-NewerVersion `
                -Current $InstalledVersion `
                -Available $AvailableVersion
        )) {
            Write-Status "KEEP" ("Plugin {0}" -f $PluginId)
            continue
        }

        if (-not (
            Confirm-Update `
                -Tool ("Claude plugin {0}" -f $PluginId) `
                -Current $InstalledVersion `
                -Available $AvailableVersion
        )) {
            Write-Status "KEEP" ("Plugin {0}" -f $PluginId)
            continue
        }

        $Code = Invoke-ClaudeNonFatal `
            -Arguments @(
                "plugin",
                "update",
                $PluginId,
                "--scope",
                "user"
            )

        if ($Code -ne 0) {
            Write-LogWarning ("Plugin update failed for {0}. Attempting repair." -f $PluginId)
            Repair-ClaudePlugin -PluginId $PluginId
        }

        if (-not (Test-ClaudePluginHealth -PluginId $PluginId)) {
            Repair-ClaudePlugin -PluginId $PluginId
        }

        Write-Status "UPDATED" ("Plugin {0}" -f $PluginId)
    }
}


# ============================================================
# CAVEMAN GLOBAL SKILLS
# ============================================================

function Get-InstalledGlobalSkillNames {
    $Temp = [System.IO.Path]::GetTempFileName()

    try {
        npx -y `
            skills@latest `
            ls `
            -g `
            --json `
            1> $Temp `
            2> $null

        if ($LASTEXITCODE -ne 0) {
            return @()
        }

        $Data = (
            Get-Content $Temp -Raw
        ) | ConvertFrom-Json

        return @(
            $Data |
            ForEach-Object { $_.name }
        )
    }
    catch {
        return @()
    }
    finally {
        Remove-Item `
            $Temp `
            -Force `
            -ErrorAction SilentlyContinue
    }
}


function Get-CavemanAvailableSkillNames {
    $Temp = Join-Path $env:TEMP "caveman-skill-catalog"

    Remove-Item `
        $Temp `
        -Recurse `
        -Force `
        -ErrorAction SilentlyContinue

    $CloneResult = Invoke-CommandCapture `
        -Command "git" `
        -Arguments @(
            "clone",
            "--depth",
            "1",
            "https://github.com/JuliusBrussee/caveman.git",
            $Temp
        )

    if ($CloneResult.ExitCode -ne 0) {
        Write-LogWarning "Could not clone Caveman skill catalog."

        if (-not [string]::IsNullOrWhiteSpace($CloneResult.Output)) {
            Write-LogBlock -Text $CloneResult.Output -State "GIT"
        }

        return @()
    }

    try {
        return @(
            Get-ChildItem `
                $Temp `
                -Filter "SKILL.md" `
                -Recurse |
            ForEach-Object { $_.Directory.Name } |
            Sort-Object -Unique
        )
    }
    finally {
        Remove-Item `
            $Temp `
            -Recurse `
            -Force `
            -ErrorAction SilentlyContinue
    }
}


function Test-CavemanSkillHealth {
    param([Parameter(Mandatory)][string]$Skill)

    $SkillFile = Join-Path `
        (Join-Path $env:USERPROFILE ".agents\skills\$Skill") `
        "SKILL.md"

    return (Test-Path $SkillFile)
}


function Install-CavemanSkill {
    param([Parameter(Mandatory)][string]$Skill)

    Write-Status "INSTALL" ("Caveman skill {0}" -f $Skill)

    npx -y `
        skills@latest `
        add `
        JuliusBrussee/caveman `
        --skill $Skill `
        --global `
        --agent codex `
        --yes `
        --copy

    if ($LASTEXITCODE -ne 0) {
        throw ("Could not install/repair skill {0}." -f $Skill)
    }
}


function Ensure-CavemanSkills {
    # --------------------------------------------------------
    # Installed global skill inventory
    # --------------------------------------------------------

    $InstalledScanStartedAt = Get-Date

    Write-Status "CHECK" "Reading installed global Agent Skills..."

    $Installed = Get-InstalledGlobalSkillNames

    $InstalledScanElapsed = (Get-Date) - $InstalledScanStartedAt

    Write-Status "DONE" (
        "Installed Agent Skills inventory completed in {0}. Found: {1}" -f
        $InstalledScanElapsed.ToString("hh\:mm\:ss"),
        $Installed.Count
    )


    # --------------------------------------------------------
    # Caveman source catalog
    # --------------------------------------------------------

    $CatalogScanStartedAt = Get-Date

    Write-Status "CHECK" "Retrieving Caveman skill catalog from GitHub..."

    $Available = Get-CavemanAvailableSkillNames

    $CatalogScanElapsed = (Get-Date) - $CatalogScanStartedAt

    Write-Status "DONE" (
        "Caveman catalog scan completed in {0}. Available: {1}" -f
        $CatalogScanElapsed.ToString("hh\:mm\:ss"),
        $Available.Count
    )


    if ($Available.Count -eq 0) {
        Write-LogWarning "Could not retrieve Caveman skill catalog."
        return
    }


    # --------------------------------------------------------
    # Local health check
    # --------------------------------------------------------

    $HealthScanStartedAt = Get-Date

    Write-Status "CHECK" "Validating local Caveman skills..."

    foreach ($Skill in $Available) {
        if ($Installed -notcontains $Skill) {
            Install-CavemanSkill -Skill $Skill
        }
        elseif (-not (Test-CavemanSkillHealth -Skill $Skill)) {
            Write-Status "BROKEN" ("Skill {0}" -f $Skill)
            Install-CavemanSkill -Skill $Skill

            if (-not (Test-CavemanSkillHealth -Skill $Skill)) {
                throw ("Skill {0} repair failed." -f $Skill)
            }

            Write-Status "REPAIRED" ("Skill {0}" -f $Skill)
        }
        else {
            Write-Status "HEALTHY" ("Skill {0}" -f $Skill)
        }
    }

    $HealthScanElapsed = (Get-Date) - $HealthScanStartedAt

    Write-Status "DONE" (
        "Local Caveman skill health check completed in {0}." -f
        $HealthScanElapsed.ToString("hh\:mm\:ss")
    )


    # --------------------------------------------------------
    # Update scan
    #
    # This command can take some time and its output is captured
    # internally. Emit explicit progress so the bootstrap never
    # appears frozen.
    # --------------------------------------------------------

    $UpdateScanStartedAt = Get-Date

    Write-Status "CHECK" (
        "Checking Agent Skills for available updates (timeout: {0}s)..." -f
        $AgentSkillsCheckTimeoutSeconds
    )

    $SkillsCheckResult = Invoke-CmdCommandWithTimeout `
        -CommandLine "npx -y skills@latest check" `
        -TimeoutSeconds $AgentSkillsCheckTimeoutSeconds `
        -OperationName "Agent Skills update scan"

    $UpdateScanElapsed = $SkillsCheckResult.Duration
    $Check = $SkillsCheckResult.Output

    if ($SkillsCheckResult.TimedOut) {
        Write-Status "TIMEOUT" (
            "Agent Skills update scan stopped after {0}. Existing skills will be preserved." -f
            $UpdateScanElapsed.ToString("hh\:mm\:ss")
        )

        if (-not [string]::IsNullOrWhiteSpace($Check)) {
            Write-LogBlock `
                -Text $Check `
                -State "SKILLS"
        }

        Write-Status "KEEP" "Existing Agent Skills preserved; update check skipped for this run."
        Write-Status "CONTINUE" "Moving to MCP configuration."
        return
    }

    Write-Status "DONE" (
        "Agent Skills update scan completed in {0} with exit code {1}." -f
        $UpdateScanElapsed.ToString("hh\:mm\:ss"),
        $SkillsCheckResult.ExitCode
    )

    if ($SkillsCheckResult.ExitCode -ne 0) {
        Write-LogWarning (
            "Agent Skills update scan failed with exit code {0}. Existing skills will be preserved." -f
            $SkillsCheckResult.ExitCode
        )

        if (-not [string]::IsNullOrWhiteSpace($Check)) {
            Write-LogBlock `
                -Text $Check `
                -State "SKILLS"
        }

        Write-Status "KEEP" "Existing Agent Skills preserved; update check skipped for this run."
        Write-Status "CONTINUE" "Moving to MCP configuration."
        return
    }

    $HasUpdates = (
        $Check -match '(?i)(found\s+[1-9]\d*\s+update|[1-9]\d*\s+update.*available)'
    )

    if (-not $HasUpdates) {
        Write-Status "CURRENT" "Global Agent Skills"
        return
    }


    if (-not (
        Confirm-Update `
            -Tool "Global Agent Skills" `
            -Current "installed versions" `
            -Available "updates detected"
    )) {
        Write-Status "KEEP" "Global Agent Skills"
        return
    }


    # --------------------------------------------------------
    # Update execution
    # --------------------------------------------------------

    $UpdateStartedAt = Get-Date

    Write-Status "UPDATE" "Global Agent Skills"
    Write-Status "CHECK" "Applying Agent Skills updates..."

    $Previous = $ErrorActionPreference

    try {
        $ErrorActionPreference = "Continue"

        npx -y `
            skills@latest `
            update `
            -g `
            -y

        $UpdateExit = $LASTEXITCODE
    }
    catch {
        $UpdateExit = 1

        Write-LogWarning (
            "Agent Skills update command failed: {0}" -f
            $_.Exception.Message
        )
    }
    finally {
        $ErrorActionPreference = $Previous
    }

    $UpdateElapsed = (Get-Date) - $UpdateStartedAt

    Write-Status "DONE" (
        "Agent Skills update command completed in {0} with exit code {1}." -f
        $UpdateElapsed.ToString("hh\:mm\:ss"),
        $UpdateExit
    )


    if ($UpdateExit -ne 0) {
        Write-LogWarning "Global skills update failed on Windows. Re-synchronizing Caveman skills directly from source."

        $FallbackStartedAt = Get-Date

        Write-Status "REPAIR" "Re-synchronizing Caveman skills from source..."

        foreach ($Skill in $Available) {
            Install-CavemanSkill -Skill $Skill
        }

        $FallbackElapsed = (Get-Date) - $FallbackStartedAt

        Write-Status "DONE" (
            "Caveman fallback synchronization completed in {0}." -f
            $FallbackElapsed.ToString("hh\:mm\:ss")
        )
    }


    # --------------------------------------------------------
    # Final post-update health check
    # --------------------------------------------------------

    $PostCheckStartedAt = Get-Date

    Write-Status "CHECK" "Validating Agent Skills after update..."

    foreach ($Skill in $Available) {
        if (-not (Test-CavemanSkillHealth -Skill $Skill)) {
            Install-CavemanSkill -Skill $Skill
        }
    }

    $PostCheckElapsed = (Get-Date) - $PostCheckStartedAt

    Write-Status "DONE" (
        "Post-update Agent Skills validation completed in {0}." -f
        $PostCheckElapsed.ToString("hh\:mm\:ss")
    )

    Write-Status "UPDATED" "Global Agent Skills"
}


# ============================================================
# MCP CONFIGURATION / HEALTH / REPAIR
# ============================================================

function Has-Mcp {
    param([Parameter(Mandatory)][string]$Name)

    $ExitCode = Invoke-ClaudeNonFatal `
        -Arguments @(
            "mcp",
            "get",
            $Name
        ) `
        -Quiet

    return ($ExitCode -eq 0)
}


function Test-McpConnected {
    param([Parameter(Mandatory)][string]$Name)

    $Previous = $ErrorActionPreference

    try {
        $ErrorActionPreference = "Continue"

        $List = (
            claude mcp list 2>&1 |
            Out-String
        )

        $Line = (
            $List -split "`r?`n" |
            Where-Object { $_ -match ("^{0}:" -f [regex]::Escape($Name)) } |
            Select-Object -First 1
        )

        if (-not $Line) {
            return $false
        }

        return ($Line -match '(?i)(Connected|√\s*Connected)')
    }
    catch {
        return $false
    }
    finally {
        $ErrorActionPreference = $Previous
    }
}


function Add-McpConfig {
    param(
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][string[]]$Arguments
    )

    $Code = Invoke-ClaudeNonFatal -Arguments $Arguments

    if ($Code -ne 0) {
        throw ("Could not configure MCP {0}." -f $Name)
    }
}


function Repair-Mcp {
    param(
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][string[]]$Arguments
    )

    Write-Status "REPAIR" ("MCP {0}" -f $Name)

    if (Has-Mcp $Name) {
        Invoke-ClaudeNonFatal `
            -Arguments @(
                "mcp",
                "remove",
                "--scope",
                "user",
                $Name
            ) |
            Out-Null
    }

    Add-McpConfig `
        -Name $Name `
        -Arguments $Arguments

    Start-Sleep -Seconds 1

    if (-not (Test-McpConnected -Name $Name)) {
        throw ("MCP {0} is still not connected after repair." -f $Name)
    }

    Write-Status "REPAIRED" ("MCP {0}" -f $Name)
}


function Ensure-Mcp {
    param(
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][string[]]$Arguments
    )

    if (-not (Has-Mcp $Name)) {
        Write-Status "INSTALL" ("MCP {0}" -f $Name)

        Add-McpConfig `
            -Name $Name `
            -Arguments $Arguments
    }

    if (-not (Test-McpConnected -Name $Name)) {
        Write-Status "BROKEN" ("MCP {0}" -f $Name)

        Repair-Mcp `
            -Name $Name `
            -Arguments $Arguments
    }
    else {
        Write-Status "HEALTHY" ("MCP {0}" -f $Name)
    }
}


function Ensure-Mcps {
    param(
        [Parameter(Mandatory)][string]$GitHubMcpExe,
        [Parameter(Mandatory)][string]$CodexMcpDirectory
    )

    Ensure-Mcp `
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

    Ensure-Mcp `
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

    Ensure-Mcp `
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
            (Join-Path $CodexMcpDirectory "dist\index.js")
        )

    Ensure-Mcp `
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
            "gemini-mcp-tool@latest"
        )

    Ensure-Mcp `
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
        }
    }

    if (-not [string]::IsNullOrWhiteSpace($DigitalOceanToken)) {
        Ensure-Mcp `
            -Name "digitalocean" `
            -Arguments @(
                "mcp",
                "add",
                "--scope",
                "user",
                "digitalocean",
                "--",
                "npx",
                "-y",
                "@digitalocean/mcp@latest",
                "--services",
                $DigitalOceanServices
            )
    }
    else {
        Write-LogWarning "DIGITALOCEAN_API_TOKEN missing. DigitalOcean MCP skipped."
        Write-LogWarning "Run scripts\configure-secrets.ps1 and run bootstrap again."
    }

    Write-Status "INFO" "AWS MCP remains disabled until error -32602 is resolved."
}


# ============================================================
# FINAL AUTHENTICATION
#
# Explicit account flow:
#
# Claude:
#   - check current auth state
#   - if authenticated, offer account switch / re-login
#   - if not authenticated, start browser HTTPS login
#
# Codex:
#   - same behavior using ChatGPT browser login
#
# AGY:
#   - launched last
#   - bootstrap does NOT infer connected/disconnected state
#   - AGY itself validates the operating-system keyring
#   - valid keyring session -> silent login
#   - no saved session -> browser HTTPS login
#   - to switch AGY account, use /logout inside AGY
#
# Existing auth is preserved unless the user explicitly chooses
# to re-login/switch account.
# ============================================================

function Test-ClaudeAuthenticated {
    if (-not (Has-Command "claude")) {
        return $false
    }

    $Result = Invoke-CommandCapture `
        -Command "claude" `
        -Arguments @(
            "auth",
            "status"
        )

    return ($Result.ExitCode -eq 0)
}


function Invoke-ClaudeLogin {
    Write-Status "LOGIN" "Starting Claude HTTPS browser login..."

    $StartedAt = Get-Date

    $Previous = $ErrorActionPreference

    try {
        $ErrorActionPreference = "Continue"

        claude auth login

        $ExitCode = $LASTEXITCODE

        if ($null -eq $ExitCode) {
            $ExitCode = 0
        }
    }
    catch {
        $ExitCode = 1

        Write-LogWarning (
            "Claude login command failed: {0}" -f
            $_.Exception.Message
        )
    }
    finally {
        $ErrorActionPreference = $Previous
    }

    $Elapsed = (Get-Date) - $StartedAt

    Write-Status "DONE" (
        "Claude login flow ended after {0} with exit code {1}." -f
        $Elapsed.ToString("hh\:mm\:ss"),
        $ExitCode
    )

    if ($ExitCode -ne 0) {
        return $false
    }

    return (Test-ClaudeAuthenticated)
}


function Invoke-ClaudeLogout {
    Write-Status "AUTH" "Signing out of the current Claude account..."

    $Result = Invoke-CommandCapture `
        -Command "claude" `
        -Arguments @(
            "auth",
            "logout"
        )

    if ($Result.ExitCode -ne 0) {
        Write-LogWarning (
            "Claude logout returned exit code {0}. Existing authentication may have been preserved." -f
            $Result.ExitCode
        )

        if (-not [string]::IsNullOrWhiteSpace($Result.Output)) {
            Write-LogBlock `
                -Text $Result.Output `
                -State "CLAUDE"
        }

        return $false
    }

    Write-Status "AUTH" "Claude account signed out."
    return $true
}


function Ensure-ClaudeLogin {
    Write-Section "CLAUDE ACCOUNT"

    Write-Status "CHECK" "Checking Claude authentication..."

    if (Test-ClaudeAuthenticated) {
        Write-Status "AUTH" "Claude Code is already authenticated."

        $Relogin = Confirm-YesNo `
            -Question "Claude is authenticated. Login again / switch account?"

        if (-not $Relogin) {
            Write-Status "KEEP" "Keeping the current Claude account."
            return
        }

        Write-Status "AUTH" "Claude account switch requested."

        if (-not (Invoke-ClaudeLogout)) {
            Write-LogWarning "Could not confirm Claude logout. Login will still be attempted."
        }
    }
    else {
        Write-Status "AUTH REQUIRED" "Claude Code is not authenticated."
    }

    Write-LogInfo "Claude will use the HTTPS browser authentication flow."

    if (Invoke-ClaudeLogin) {
        Write-Status "AUTH" "Claude Code authentication confirmed."
    }
    else {
        Write-LogWarning "Claude authentication could not be confirmed after the login flow."
    }
}


function Test-CodexAuthenticated {
    if (-not (Has-Command "codex")) {
        return $false
    }

    $Result = Invoke-CommandCapture `
        -Command "codex" `
        -Arguments @(
            "login",
            "status"
        )

    return ($Result.ExitCode -eq 0)
}


function Invoke-CodexLogin {
    Write-Status "LOGIN" "Starting Codex / ChatGPT HTTPS browser login..."

    $StartedAt = Get-Date

    $Previous = $ErrorActionPreference

    try {
        $ErrorActionPreference = "Continue"

        codex login

        $ExitCode = $LASTEXITCODE

        if ($null -eq $ExitCode) {
            $ExitCode = 0
        }
    }
    catch {
        $ExitCode = 1

        Write-LogWarning (
            "Codex login command failed: {0}" -f
            $_.Exception.Message
        )
    }
    finally {
        $ErrorActionPreference = $Previous
    }

    $Elapsed = (Get-Date) - $StartedAt

    Write-Status "DONE" (
        "Codex login flow ended after {0} with exit code {1}." -f
        $Elapsed.ToString("hh\:mm\:ss"),
        $ExitCode
    )

    if ($ExitCode -ne 0) {
        return $false
    }

    return (Test-CodexAuthenticated)
}


function Invoke-CodexLogout {
    Write-Status "AUTH" "Signing out of the current Codex account..."

    $Result = Invoke-CommandCapture `
        -Command "codex" `
        -Arguments @(
            "logout"
        )

    if ($Result.ExitCode -ne 0) {
        Write-LogWarning (
            "Codex logout returned exit code {0}. Existing authentication may have been preserved." -f
            $Result.ExitCode
        )

        if (-not [string]::IsNullOrWhiteSpace($Result.Output)) {
            Write-LogBlock `
                -Text $Result.Output `
                -State "CODEX"
        }

        return $false
    }

    Write-Status "AUTH" "Codex account signed out."
    return $true
}


function Ensure-CodexLogin {
    Write-Section "CODEX ACCOUNT"

    Write-Status "CHECK" "Checking Codex authentication..."

    if (Test-CodexAuthenticated) {
        Write-Status "AUTH" "Codex CLI is already authenticated."

        $Relogin = Confirm-YesNo `
            -Question "Codex is authenticated. Login again / switch ChatGPT account?"

        if (-not $Relogin) {
            Write-Status "KEEP" "Keeping the current Codex account."
            return
        }

        Write-Status "AUTH" "Codex account switch requested."

        if (-not (Invoke-CodexLogout)) {
            Write-LogWarning "Could not confirm Codex logout. Login will still be attempted."
        }
    }
    else {
        Write-Status "AUTH REQUIRED" "Codex CLI is not authenticated."
    }

    Write-LogInfo "Codex will use the ChatGPT HTTPS browser authentication flow."

    if (Invoke-CodexLogin) {
        Write-Status "AUTH" "Codex CLI authentication confirmed."
    }
    else {
        Write-LogWarning "Codex authentication could not be confirmed after the login flow."
    }
}


function Launch-AgyLogin {
    Write-Section "AGY ACCOUNT"

    Write-Status "CHECK" "Delegating AGY authentication validation to the AGY CLI."
    Write-Status "INFO" "Bootstrap will not mark AGY as connected or disconnected before launch."

    Write-LogInfo "AGY is launched last."
    Write-LogInfo "AGY itself checks the operating-system keyring."
    Write-LogInfo "If a valid profile exists, AGY authenticates silently."
    Write-LogInfo "If no valid saved session exists, AGY opens the default browser for Google HTTPS sign-in."
    Write-LogInfo "To change the AGY account, type /logout inside AGY, then authenticate again."
    Write-LogInfo "The account shown in the AGY banner is the authoritative authentication state for this interactive session."
    Write-Host ""

    Write-Status "LAUNCH" "Starting AGY interactive session..."

    $AgySessionStartedAt = Get-Date

    $Previous = $ErrorActionPreference

    try {
        $ErrorActionPreference = "Continue"

        agy

        $AgyExitCode = $LASTEXITCODE

        if ($null -eq $AgyExitCode) {
            $AgyExitCode = 0
        }
    }
    catch {
        $AgyExitCode = 1

        Write-LogWarning (
            "AGY interactive session ended with an execution error: {0}" -f
            $_.Exception.Message
        )
    }
    finally {
        $ErrorActionPreference = $Previous
    }

    $AgySessionElapsed = (Get-Date) - $AgySessionStartedAt

    Write-Status "DONE" (
        "AGY interactive session ended after {0} with exit code {1}." -f
        $AgySessionElapsed.ToString("hh\:mm\:ss"),
        $AgyExitCode
    )

    if ($AgyExitCode -eq 0) {
        Write-Status "AUTH" "AGY session completed normally. Authentication state was managed by AGY itself."
    }
    else {
        Write-LogWarning "AGY exited with a non-zero code. Bootstrap will not infer that this means the account was disconnected."
    }
}


function Ensure-InteractiveAccounts {
    Write-Section "INTERACTIVE ACCOUNT LOGIN"

    Write-Status "ORDER" "1/3 Claude"
    Ensure-ClaudeLogin

    Write-Status "ORDER" "2/3 Codex"
    Ensure-CodexLogin

    Write-Status "ORDER" "3/3 AGY"
    Launch-AgyLogin
}


# ============================================================
# MAIN
# ============================================================

Start-BootstrapTranscript

try {

Write-Section "DMACO DEVELOPMENT ENVIRONMENT"

if (-not (Has-Command "winget")) {
    throw "winget is required."
}

New-Item `
    -ItemType Directory `
    -Force `
    -Path $ToolsHome |
    Out-Null

Refresh-Path


# ============================================================
# PHASE 1 - BASE TOOLS: INSTALL / HEALTH / REPAIR
# ============================================================

Write-Section "BASE TOOLS - HEALTH CHECK"

foreach ($Package in $ManagedWingetPackages) {
    Ensure-BaseComponent -Component $Package
}

# Python integrity note:
# The managed WinGet package is Python 3.12, but another Python can be
# earlier in PATH. We do not silently rewrite the user's persistent PATH.
$PythonText = Get-CommandVersionText `
    -Command "python" `
    -Arguments @("--version")

$PythonVersion = Get-SemVerFromText $PythonText

if (
    -not [string]::IsNullOrWhiteSpace($PythonVersion) -and
    $PythonVersion -notmatch '^3\.12\.'
) {
    $PythonCommand = Get-Command python -ErrorAction SilentlyContinue
    $PythonPath = if ($PythonCommand) { [string]$PythonCommand.Source } else { "unknown" }

    $PythonWarning = (
        "The 'python' command resolves to {0} at {1}. The managed environment targets Python 3.12. " +
        "Bootstrap will preserve the existing default Python instead of changing PATH automatically."
    ) -f $PythonVersion, $PythonPath

    Write-LogWarning $PythonWarning
}

Refresh-Path

if (-not (Has-Command "npm")) {
    throw "npm is required but was not found after Node health check."
}

if (-not (Test-CommandHealth -Command "npm" -Arguments @("--version"))) {
    Write-Status "BROKEN" "npm"

    $NodeComponent = (
        $ManagedWingetPackages |
        Where-Object { $_.Command -eq "node" } |
        Select-Object -First 1
    )

    Install-WingetComponent `
        -Component $NodeComponent `
        -Force

    Refresh-Path

    if (-not (Test-CommandHealth -Command "npm" -Arguments @("--version"))) {
        throw "npm repair failed."
    }

    Write-Status "REPAIRED" "npm"
}
else {
    Write-Status "HEALTHY" (
        "npm {0}" -f (
            Get-CommandVersionText `
                -Command "npm" `
                -Arguments @("--version")
        )
    )
}

Write-Section "OPTIONAL TOOLS"
Ensure-Obsidian


# ============================================================
# PHASE 2 - BASE TOOL UPDATE CHECK
# ============================================================

Write-Section "BASE TOOLS - UPDATE CHECK"

$WingetCatalog = Get-WingetUpgradeCatalog

foreach ($Package in $ManagedWingetPackages) {
    Offer-WingetUpdate `
        -Component $Package `
        -Catalog $WingetCatalog
}

Offer-ObsidianUpdate -Catalog $WingetCatalog

Refresh-Path


# ============================================================
# PHASE 3 - AI CLIs
# ============================================================

Write-Section "AI CLIS - HEALTH / REPAIR / UPDATE"

Ensure-Claude
Ensure-Codex
Ensure-Agy


# ============================================================
# PHASE 4 - CLAUDE GLOBAL CONFIG
# ============================================================

Write-Section "CLAUDE GLOBAL CONFIG"

Sync-ClaudeGlobalConfig


# ============================================================
# PHASE 5 - MCP COMPONENTS
# ============================================================

Write-Section "MCP COMPONENTS - HEALTH / REPAIR / UPDATE"

$GitHubMcpExe = Ensure-GitHubMcpServer
$CodexMcpDirectory = Ensure-CodexMcpWrapper


# ============================================================
# PHASE 6 - CLAUDE MARKETPLACES / PLUGINS
# ============================================================

Write-Section "CLAUDE PLUGINS - HEALTH / REPAIR / UPDATE"

Ensure-ClaudeMarketplace `
    -Name "caveman" `
    -Source "JuliusBrussee/caveman"

Ensure-ClaudeMarketplace `
    -Name "claude-plugins-official" `
    -Source "anthropics/claude-plugins-official"

Refresh-ClaudeMarketplaces

Ensure-ClaudePlugins


# ============================================================
# PHASE 7 - AGENT SKILLS
# ============================================================

Write-Section "AGENT SKILLS - HEALTH / REPAIR / UPDATE"

Ensure-CavemanSkills


# ============================================================
# PHASE 8 - MCP CONFIGURATION
# ============================================================

Write-Section "MCP CONFIGURATION - HEALTH / REPAIR"

Ensure-Mcps `
    -GitHubMcpExe $GitHubMcpExe `
    -CodexMcpDirectory $CodexMcpDirectory


# ============================================================
# PHASE 9 - FINAL VALIDATION
# ============================================================

Write-Section "FINAL VALIDATION"

Write-Host "Claude Code:"
claude --version

Write-Host ""
Write-Host "Codex CLI:"
codex --version

Write-Host ""
Write-Host "Google Antigravity / AGY:"
agy --version

Write-Host ""
Write-Host "Node:"
node --version

Write-Host ""
Write-Host "npm:"
npm --version

Write-Host ""
Write-Host "Python:"
python --version

Write-Host ""
Write-Host "uv:"
uv --version

Write-Host ""
Write-Host "AWS CLI:"
aws --version

Write-Host ""
Write-Host "Git:"
git --version

Write-Host ""
Write-Host "GitHub CLI:"
gh --version |
    Select-Object -First 1

Write-Host ""
Write-Host "Claude plugins:"
claude plugin list

Write-Host ""
Write-Host "MCP servers:"
claude mcp list

Write-Host ""
Write-Host "Global Agent Skills:"
npx -y `
    skills@latest `
    ls `
    -g `
    -a codex


# ============================================================
# PHASE 10 - INTERACTIVE HTTPS LOGIN
#
# Order requested:
#   1. Claude
#   2. Codex
#   3. AGY
#
# Claude/Codex authentication is explicitly checked.
# If already authenticated, the user can keep the account or
# explicitly request logout + HTTPS re-login to switch accounts.
# AGY is launched last; bootstrap does not infer its auth state.
# AGY validates the OS keyring itself and opens the browser only when needed.
# Use /logout inside AGY to switch accounts.
# ============================================================

Ensure-InteractiveAccounts


# ============================================================
# COMPLETE
#
# Note: This line is normally reached only after exiting AGY.
# ============================================================

Write-Section "BOOTSTRAP COMPLETE"

Write-LogInfo "Policy:"
Write-LogInfo "Missing component  -> installed automatically"
Write-LogInfo "Broken component   -> repaired automatically"
Write-LogInfo "Current component  -> untouched"
Write-LogInfo "Update available   -> S/N confirmation"
Write-LogInfo "Newer local build  -> never downgraded"
Write-LogInfo ("External update checks -> bounded; Agent Skills timeout = {0}s" -f $AgentSkillsCheckTimeoutSeconds)
Write-LogInfo "Account flow          -> Claude -> Codex -> AGY"
Write-LogInfo "Authenticated account -> keep or explicitly switch/re-login"
Write-LogInfo "AGY auth state         -> never inferred by bootstrap; AGY banner/session is authoritative"
Write-Host ""
Write-LogInfo "Authentication and credentials were preserved whenever possible."
Write-Host ""

}
finally {
    Stop-BootstrapTranscript
}
