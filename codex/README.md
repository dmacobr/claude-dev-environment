# Codex Global Configuration

Codex is installed globally by `scripts/bootstrap.ps1`.

Global Caveman skills are installed through the `skills` CLI and normally live under:

    ~/.agents/skills/

Authentication and runtime state are intentionally not synchronized.

Do not commit:

    ~/.codex/auth.json
    ~/.codex/sessions/
    ~/.codex/sqlite/
    ~/.codex/*.sqlite
    ~/.codex/.sandbox-secrets/

The global Codex configuration can be added to this repository later after `config.toml` has been reviewed and sanitized.
