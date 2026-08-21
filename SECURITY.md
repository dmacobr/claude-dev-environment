# Development Environment Security

This repository contains declarative configuration used to reproduce the development environment across machines.

Never commit:

- passwords
- API keys
- OAuth tokens
- cookies
- private keys
- Claude credentials
- GitHub credentials
- AWS credentials
- Codex authentication data
- browser sessions
- local environment files
- SQLite databases
- Claude conversation history
- Codex sessions or memories

Authentication must always be performed locally on each machine.

The repository describes how tools are installed and configured, but does not contain authentication material.
