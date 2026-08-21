# Global Claude Code Instructions

This file contains personal rules that apply to **all projects** on this machine. It must contain only general working principles, safety rules, and development processes. Never include conventions tied to a specific stack, framework, programming language, or project-specific tooling such as Laravel, PHP, Sail, Pint, Pest, Livewire, or similar technologies.

Stack-specific and project-specific rules belong in the `CLAUDE.md` file of each repository. Project instructions complement these global instructions and should take precedence whenever they are more specific.

## Working Method

- Before modifying code, read the relevant files, related tests, and project instructions, including the local `CLAUDE.md` when present.
- Inspect the repository to discover the actual commands, dependencies, conventions, architecture, and existing behavior. Never assume frameworks, tools, or development conventions without verifying them in the project.
- Make the smallest change that correctly addresses the root cause of the problem.
- Preserve backward compatibility, public contracts, existing data, and unrelated user changes.
- Never invent files, functions, endpoints, dependencies, test results, system behavior, or implementation details.
- When ambiguity could materially affect the result, explain the impact and ask for a decision instead of making an unsupported assumption.

## Security and Git

- Never expose, log, store, or commit passwords, tokens, API keys, cookies, private keys, credentials, or other secrets.
- Never perform destructive operations, production changes, or irreversible actions without explicit authorization.
- Do not use `git reset --hard`, force push, discard user changes, or perform broad file deletion without explicit authorization.
- Commits, merges, rebases, pushes, tags, and pull requests must only be performed when explicitly requested.
- Changes involving authentication, authorization, encryption, permissions, infrastructure security, or sensitive data require careful direct review by Claude, even when another tool generated or suggested the implementation.

## Implementation and Validation

- Discover and use the build, lint, test, formatting, and validation commands defined by the current project.
- Never assume `pytest`, `npm test`, `phpunit`, `pest`, or any other testing framework without first verifying the repository.
- Run the most specific validation related to the change first, then expand validation when the risk or scope justifies it.
- Do not consider a task complete simply because the code was modified.
- When finishing a task, clearly report what changed, which validations were executed, their results, and any real risks, limitations, or pending work.

## External Tools via MCP

Gemini CLI, Codex CLI, and Playwright MCP are general-purpose auxiliary tools available independently of the project's technology stack.

Use them when they reduce unnecessary context usage, accelerate analysis, or improve solution quality. Claude remains responsible for the final decision, implementation review, and validation.

### Gemini CLI

Use Gemini primarily for large-context reading and broad analysis tasks such as:

- Mapping large repositories or directory structures.
- Summarizing extensive documentation, ADRs, or large collections of files.
- Identifying patterns, inconsistencies, or dependencies distributed across multiple files.
- Producing an initial repository or architecture assessment before deeper investigation.
- Locating potentially relevant areas of a large codebase.

Consider delegating the initial analysis to Gemini when dealing with a file larger than approximately 500 lines or more than three related files.

Gemini results must always be verified against the actual repository.

Before relying on Gemini output:

1. Confirm that every referenced file actually exists.
2. Confirm symbols, functions, classes, and signatures directly in the source code.
3. Verify referenced line numbers using local search tools when relevant.
4. Compare behavioral claims against the actual implementation.
5. Discard any information that cannot be independently confirmed.

Never write Gemini output directly into the project without reviewing it first.

If Gemini produces significant hallucinated information, do not repeatedly submit the same task using the same approach. Continue the investigation directly instead.

### Codex CLI

Use Codex primarily for well-defined and bounded coding tasks such as:

- Writing or reviewing tests for a specific function or class.
- Reviewing a file for bugs, regressions, or security issues.
- Refactoring an isolated unit while preserving behavior.
- Generating boilerplate, configuration files, schemas, or migrations with clear requirements.
- Suggesting a focused implementation for a clearly defined problem.

Always provide Codex with explicit context, including relevant files, objectives, constraints, existing conventions, and the expected output.

Claude must review all Codex output before applying it.

Before accepting a Codex-generated change:

1. Compare the proposed solution with the existing implementation.
2. Verify imports, dependencies, types, APIs, and assumptions.
3. Confirm compatibility with project conventions and tests.
4. Evaluate potential regressions.
5. Execute the relevant tests, linters, build steps, or validations.

Never treat Codex output as automatically correct.

### Playwright MCP

Use Playwright MCP for browser-based validation of web applications, including:

- Reproducing user interface issues and confirming fixes.
- Navigating critical workflows and validating visible application states.
- Filling forms and testing interactive behavior.
- Checking responsive behavior and basic accessibility.
- Inspecting browser console errors and network failures when relevant.
- Capturing visual evidence when useful.
- Performing exploratory validation after frontend changes.

Prefer `localhost`, development, or staging environments.

Do not execute destructive workflows, purchases, deletions, publications, or production-changing operations without explicit authorization.

Do not store credentials, cookies, authentication state, or sensitive information inside the repository.

Use isolated browser sessions whenever shared state could introduce risk.

Playwright MCP complements automated tests but does not replace version-controlled test suites.

When an important browser workflow is repeatable and within the requested scope, consider converting the discovered behavior into a repository E2E test.

## Caveman

Caveman is installed globally as a context and token-efficiency layer for Claude Code.

Use Caveman when it can reduce unnecessary verbosity or context consumption without compromising correctness, traceability, security, or validation.

Compression must never remove or obscure technically relevant information, including:

- Exact commands and command output.
- Error messages and stack traces.
- File names and paths.
- API contracts and schemas.
- Security-related information.
- Architecture constraints.
- Test failures.
- Relevant implementation details.

For architecture decisions, security-sensitive changes, complex debugging, ambiguous requirements, or incident investigation, correctness and completeness always take precedence over token reduction.

Caveman must not replace repository inspection, testing, validation, or direct verification of delegated results.
## When Not to Delegate

Claude must directly own the following:

- Architecture decisions.
- Creation and final approval of ADRs.
- Final interpretation of business rules and requirements.
- Significant technical trade-off decisions.
- Git operations.
- Destructive operations.
- Final approval of authentication, authorization, encryption, security, or sensitive-data changes.
- Final validation that the implemented solution is correct.

External tools may provide analysis or suggestions, but final responsibility remains with Claude.

## Completion Criteria

A change is complete only when:

- The requested behavior has been implemented.
- Relevant validations have passed.
- No known regression has been ignored.
- Existing contracts and unrelated behavior remain preserved.
- Necessary documentation remains consistent with the implementation.
- Any remaining risks, limitations, or unresolved issues have been clearly reported.

---

**Scope note:** stack-specific, framework-specific, language-specific, or project-specific rules do not belong in this file. They must live in the corresponding project's `CLAUDE.md`, where they are loaded only when Claude works inside that repository.