
Contato
https://www.linkedin.com/in/deidson-macedo


# Claude Development Environment

Reproducible, self-healing Windows development environment for Claude Code, Codex CLI, Google Antigravity CLI (AGY), Claude plugins, Codex Agent Skills and MCP integrations.

The repository is designed to configure a new developer machine without synchronizing credentials, sessions, tokens or other private runtime state.

## Related projects

This repository provisions the machine (installs, updates, repairs). The follow-up layer built on top of it is [dmacobr/universal-ai-agent-memory-bridge](https://github.com/dmacobr/universal-ai-agent-memory-bridge) — shared memory/context between Claude, Codex and Gemini/Antigravity, assuming this bootstrap already ran. It needs, beyond the base tools managed here: PowerShell 7 (`pwsh`, managed as of bootstrap v7.3) and Obsidian (optional, managed as of v7.3). A second Claude profile (`CLAUDE_CONFIG_DIR`) for that project's optional dual-account track can be scaffolded with `scripts\ensure-secondary-claude-profile.ps1` (never logs in automatically).

Step-by-step combined walkthrough (in Portuguese): [docs/GUIA-DE-USO.md](https://github.com/dmacobr/universal-ai-agent-memory-bridge/blob/main/docs/GUIA-DE-USO.md) in that repository.

## Bootstrap behavior

Run:

```powershell
Set-ExecutionPolicy -Scope Process Bypass -Force
.\scripts\bootstrap.ps1
```

The bootstrap follows this policy:

```text
Missing component
-> install automatically

Existing component
-> run health check

Broken component
-> repair/reinstall automatically
-> preserve authentication/configuration whenever possible
-> validate again

Healthy component
-> check available version

Newer stable version available
-> ask S/N before updating

Current version
-> continue without prompting

Local version newer than the published stable version
-> preserve it
-> never downgrade automatically
```

The current bootstrap line is V7.4.

## Timeline and logs

Every relevant bootstrap event includes:

- local date and time with hour, minute and second;
- elapsed time since bootstrap start;
- operation state such as `HEALTHY`, `CHECK`, `DONE`, `REPAIR`, `TIMEOUT`, `UPDATE` or `AUTH`.

Example:

```text
[2026-08-21 14:10:25] [+00:00:31] [CHECK] Checking Agent Skills for available updates...
```

A complete PowerShell transcript is written to:

```text
%LOCALAPPDATA%\DMACO\logs
```

Example:

```text
C:\Users\<user>\AppData\Local\DMACO\logs\bootstrap-20260821-141000.log
```

The Agent Skills update scan has a 120-second timeout so a stalled `npx skills@latest check` cannot block the rest of the bootstrap.

## Architecture

Global Claude instructions live at:

```text
~/.claude/CLAUDE.md
```

The canonical repository copy is:

```text
claude/CLAUDE.md
```

Global Claude rules live under:

```text
~/.claude/rules/
```

and are synchronized from:

```text
claude/rules/
```

Each application repository may also contain its own:

```text
./CLAUDE.md
```

Project instructions complement the global rules and should contain stack-specific or project-specific guidance.

## Initial machine setup

Clone:

```powershell
gh repo clone dmacobr/claude-dev-environment
```

Enter the repository:

```powershell
cd "$env:USERPROFILE\claude-dev-environment"
```

Configure local secrets when required:

```powershell
.\scripts\configure-secrets.ps1
```

Run bootstrap:

```powershell
Set-ExecutionPolicy -Scope Process Bypass -Force
.\scripts\bootstrap.ps1
```

Validate:

```powershell
.\scripts\doctor.ps1
```

## Managed base tools

The environment checks, installs when missing, validates and repairs:

- Git
- GitHub CLI
- Node.js
- npm
- Python
- uv
- AWS CLI
- PowerShell 7 (`pwsh`)
- Claude Code
- Codex CLI
- Google Antigravity CLI (`agy`)

The bootstrap currently manages the WinGet Python 3.12 package, but it does not silently rewrite the user's persistent `PATH`. If another Python installation appears first in `PATH`, the bootstrap reports the mismatch and preserves the current default.

### Optional tools

Checked/installed on a best-effort basis — a failure here only warns, it never fails the bootstrap:

- **Obsidian**: not on `PATH` after a winget install and has no usable `--version` output, so it is checked by file path instead of by command name (install, and now also the update-check/prompt, as of v7.4). Needed for [universal-ai-agent-memory-bridge](https://github.com/dmacobr/universal-ai-agent-memory-bridge)'s Obsidian vault (Etapa 5), not by anything in this repository itself.

## AI CLI update policy

### Claude Code

- Stable channel.
- Background auto-update is disabled so the bootstrap controls update approval.
- A local Claude version newer than the currently published stable channel is preserved.
- Existing Claude authentication is preserved unless the user explicitly asks to switch account.

### Codex CLI

- Checks the normal current release.
- Preserves the installation method when possible.
- Existing authentication is preserved unless the user explicitly asks to switch ChatGPT account.

### Google Antigravity CLI

- Checks the current official release.
- Background auto-update is disabled so the bootstrap controls update approval.
- The bootstrap does **not** infer whether AGY is connected or disconnected.
- AGY itself validates the operating-system keyring when launched.
- The account displayed in the AGY interactive banner is the authoritative authentication state for that session.

## Final authentication flow

At the end of a successful bootstrap:

```text
1. Claude
2. Codex
3. AGY
```

For Claude and Codex:

- authentication state is checked explicitly;
- if already authenticated, the user can keep the current account;
- the user may explicitly request logout + HTTPS re-login to switch account.

AGY is launched last. It checks its own keyring/session state and opens browser authentication only when required.

To switch AGY account, use:

```text
/logout
```

inside AGY.

## Global Claude plugins

Managed plugins:

```text
caveman@caveman
claude-md-management@claude-plugins-official
code-simplifier@claude-plugins-official
security-guidance@claude-plugins-official
superpowers@claude-plugins-official
```

Missing managed plugins are installed automatically.

Existing plugins are health-checked. If a managed plugin is unhealthy, the bootstrap attempts repair. If a newer version is detected, the bootstrap asks before updating.

The bootstrap does not install arbitrary marketplace plugins.

## Codex Agent Skills

Caveman skills are installed globally for Codex and normally live at:

```text
~/.agents/skills/
```

The managed Caveman source currently exposes 20 skills, including:

```text
cavecrew
caveman
caveman-commit
caveman-compress
caveman-discover
caveman-evidence-review
caveman-explore
caveman-help
caveman-learn
caveman-manage
caveman-optimize
caveman-review
caveman-setup
caveman-stats
investigate-first
lean-build
migration
safe-refactor
surgical-patch
verify-and-stop
```

The bootstrap:

- installs missing skills;
- verifies copied `SKILL.md` files;
- repairs missing/broken copies;
- checks for updates;
- limits the update scan to 120 seconds;
- preserves existing healthy skills if the update check times out.

## Global MCP servers

The environment configures:

### Context7

```text
https://mcp.context7.com/mcp
```

### GitHub MCP

Local executable:

```text
%USERPROFILE%\Tools\github-mcp-server\github-mcp-server.exe
```

Configured read-only with:

```text
repos,issues,pull_requests,actions,code_security
```

and OAuth scopes:

```text
repo,read:org
```

### Codex CLI MCP

Local wrapper:

```text
%USERPROFILE%\codex-cli-mcp-tool\dist\index.js
```

### Gemini CLI MCP

```text
npx -y gemini-mcp-tool@latest
```

### Playwright MCP

```text
npx -y @playwright/mcp@latest
```

### DigitalOcean MCP

```text
npx -y @digitalocean/mcp@latest
```

Managed services:

```text
droplets
apps
databases
networking
spaces
docs
```

Authentication is read from the local user/process environment variable:

```text
DIGITALOCEAN_API_TOKEN
```

The token is never stored in this repository.

### AWS MCP

AWS MCP remains intentionally disabled while the known reference configuration returns MCP error:

```text
-32602 Invalid request parameters
```

AWS CLI itself remains part of the managed base environment.

## Health and repair

The bootstrap treats successful command execution as a health check rather than merely checking whether a file exists.

Examples:

```text
git --version
claude --version
codex --version
agy --version
```

It also validates:

- GitHub MCP executable;
- Codex MCP build artifact;
- Claude plugins;
- Caveman Agent Skills;
- Claude MCP connectivity.

For an unhealthy component, the bootstrap attempts a targeted repair before failing.

## Doctor

`doctor.ps1` is read-only. It reports environment health without intentionally changing configuration.

Run:

```powershell
.\scripts\doctor.ps1
```

It checks:

- core tools and versions;
- command paths;
- Python default resolution;
- bootstrap PowerShell syntax;
- manifest JSON validity;
- global `CLAUDE.md` synchronization;
- Claude and Codex authentication;
- AGY version without guessing authentication state;
- Claude plugins;
- MCP servers;
- Codex global skills;
- GitHub MCP;
- Codex MCP;
- repository status.

## Synchronization

Apply repository configuration to the current machine:

```powershell
.\scripts\sync-pull.ps1
```

Copy supported current-machine configuration into the repository:

```powershell
.\scripts\sync-push.ps1
```

Review changes before committing:

```powershell
git diff --check
git diff
git status
```

Then explicitly:

```powershell
git add .
git commit -m "chore: sync development environment"
git push origin main
```

## Security

Credentials and runtime state are never synchronized.

Do not commit:

- Claude credentials, sessions, history, cache or runtime state;
- Codex authentication or sessions;
- AGY keyring credentials;
- GitHub tokens;
- DigitalOcean tokens;
- AWS credentials;
- cookies, private keys or other secrets.

See `SECURITY.md` for the repository security policy.

## Important operational rules

- Do not use `npm audit fix --force` automatically.
- Do not delete authentication/configuration directories as a repair strategy.
- Do not silently downgrade tools.
- Do not silently rewrite the user's persistent `PATH`.
- Do not install every plugin from a marketplace.
- Do not treat AGY launch state as proof of disconnection; AGY manages its own authentication state.
