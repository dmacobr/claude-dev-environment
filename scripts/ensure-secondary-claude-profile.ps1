<#
.SYNOPSIS
Scaffolds (does not authenticate) a secondary Claude Code profile directory.

.DESCRIPTION
This script is OPTIONAL and is never called by bootstrap.ps1. It exists to
support the follow-up project universal-ai-agent-memory-bridge, which uses a
second Claude Pro account in parallel with the primary one via the official
CLAUDE_CONFIG_DIR environment variable (a separate config/credentials/session
directory per profile - see Claude Code's own documentation).

This script does ONLY two things:
  1. Creates -ProfileDir if it does not exist yet (just an empty directory;
     nothing is copied into it, no credential of any kind is touched).
  2. Reports, read-only, whether that directory already looks authenticated
     (presence of a .credentials.json file inside it) - informational only.

It NEVER runs "claude login", "claude logout", or copies credentials from
the primary profile. Authenticating the secondary profile is always a
manual, explicit action by the user:

    $env:CLAUDE_CONFIG_DIR = "C:\Users\<you>\.claude-account2"
    claude login

Run that in a NEW terminal/session so it does not leak into your normal
$env:CLAUDE_CONFIG_DIR-less shell. Close that terminal (or unset the
variable) when done to go back to the primary profile.

.PARAMETER ProfileDir
Path to the secondary profile directory. Defaults to
"$HOME\.claude-account2", matching what universal-ai-agent-memory-bridge
already documents.

.EXAMPLE
.\scripts\ensure-secondary-claude-profile.ps1

.EXAMPLE
.\scripts\ensure-secondary-claude-profile.ps1 -ProfileDir "D:\profiles\claude-work"
#>
[CmdletBinding()]
param(
    [string]$ProfileDir = (Join-Path $HOME ".claude-account2")
)

$ErrorActionPreference = "Stop"

function Get-TimePrefix {
    return "[{0}]" -f (Get-Date).ToString("yyyy-MM-dd HH:mm:ss")
}

function Write-Info {
    param([string]$Text)
    Write-Host ("{0} {1}" -f (Get-TimePrefix), $Text)
}

Write-Info ("Secondary Claude profile directory: {0}" -f $ProfileDir)

if (-not (Test-Path -LiteralPath $ProfileDir -PathType Container)) {
    New-Item -ItemType Directory -Path $ProfileDir -Force | Out-Null
    Write-Info "Directory created."
}
else {
    Write-Info "Directory already exists - left untouched."
}

$CredentialsPath = Join-Path $ProfileDir ".credentials.json"

if (Test-Path -LiteralPath $CredentialsPath -PathType Leaf) {
    Write-Info "This profile already looks authenticated (.credentials.json present)."
}
else {
    Write-Info "This profile is NOT authenticated yet (.credentials.json absent)."
    Write-Info "To authenticate it manually, in a separate terminal run:"
    Write-Info ("    `$env:CLAUDE_CONFIG_DIR = `"{0}`"" -f $ProfileDir)
    Write-Info "    claude login"
}

Write-Info "This script never ran claude login/logout and never touched the primary profile."
