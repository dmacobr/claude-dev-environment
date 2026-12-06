$ErrorActionPreference = "Continue"

$Repo = Split-Path $PSScriptRoot -Parent

function Get-Version {
    param(
        [string]$Command,
        [string[]]$Arguments
    )

    if (-not (
        Get-Command $Command -ErrorAction SilentlyContinue
    )) {
        return $null
    }

    return (
        (& $Command @Arguments 2>&1) |
        Select-Object -First 1
    ).ToString().Trim()
}

$Versions = [ordered]@{
    generatedAt = (Get-Date).ToString("yyyy-MM-ddTHH:mm:ss")
    computer     = $env:COMPUTERNAME

    claude = Get-Version "claude" @("--version")
    codex  = Get-Version "codex" @("--version")
    node   = Get-Version "node" @("--version")
    npm    = Get-Version "npm" @("--version")
    python = Get-Version "python" @("--version")
    uv     = Get-Version "uv" @("--version")
    aws    = Get-Version "aws" @("--version")
    git    = Get-Version "git" @("--version")
    gh     = Get-Version "gh" @("--version")
    pwsh   = Get-Version "pwsh" @("--version")
}

$Versions |
    ConvertTo-Json -Depth 4 |
    Set-Content `
        "$Repo\manifests\versions.json" `
        -Encoding UTF8

Write-Host "versions.json updated."