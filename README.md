# Claude Development Environment

Reproducible and synchronized Windows development environment for Claude Code, Codex CLI and supporting MCP tools.

## Architecture

Global Claude instructions live in:

    ~/.claude/CLAUDE.md

The repository stores the canonical version at:

    claude/CLAUDE.md

Each application repository may contain its own:

    ./CLAUDE.md

Project instructions complement the global rules.

## Initial machine setup

Clone:

    gh repo clone dmacobr/claude-dev-environment

Enter:

    cd ~/claude-dev-environment

Run:

    Set-ExecutionPolicy -Scope Process Bypass
    ./scripts/bootstrap.ps1

Validate:

    ./scripts/doctor.ps1

## Synchronization

Apply Git repository configuration to the current machine:

    ./scripts/sync-pull.ps1

Copy the current machine configuration into the repository:

    ./scripts/sync-push.ps1

Review changes before committing:

    git diff
    git status

Then explicitly:

    git add .
    git commit -m "chore: sync development environment"
    git push

## Global Claude plugins

The environment installs:

    Caveman
    Claude MD Management
    Code Simplifier
    Security Guidance
    Superpowers

## Global MCP servers

The environment configures:

    Context7
    GitHub MCP
    Codex CLI MCP
    Gemini MCP
    Playwright MCP

AWS MCP is currently intentionally excluded because the reference environment reports MCP error -32602.

## Codex

Codex CLI is installed globally.

Caveman skills are installed globally through the skills CLI and normally live at:

    ~/.agents/skills/

## Security

Credentials and runtime state are never synchronized.

See SECURITY.md.
