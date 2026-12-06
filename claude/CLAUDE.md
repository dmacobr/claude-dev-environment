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

**Before starting any task that matches one of the listed use cases below for Gemini, Codex, or Playwright MCP, delegate to that tool first.** Doing the task directly is the exception, not the default. Going direct requires a stated reason (e.g., the task is exploratory and requires an interactive debugging loop Claude is already running, the tool is unavailable, or the task is trivial enough that delegating would cost more than it saves) — not silence. "I'll just do this myself, it's quick" is exactly the rationalization this rule exists to block: a task being quick to do directly does not make it more consistent with this policy than handing it to the right tool first.

### Gemini CLI

Delegate to Gemini, by default, large-context reading and broad analysis tasks such as:

- Mapping large repositories or directory structures.
- Summarizing extensive documentation, ADRs, or large collections of files.
- Identifying patterns, inconsistencies, or dependencies distributed across multiple files.
- Producing an initial repository or architecture assessment before deeper investigation.
- Locating potentially relevant areas of a large codebase.

Delegate the initial analysis to Gemini whenever a file is larger than approximately 500 lines or more than three related files are involved — this threshold is a trigger to delegate, not a judgment call to weigh each time.

**Known limitation:** Gemini's `@file` references are hard-restricted to the current Claude Code session's project directory — it refuses any path outside it, with no override available. To delegate analysis of a *different* local repository, read it directly instead, or start a new session rooted there.

**Red flags that mean "delegate, don't go direct":**

| Thought | Reality |
|---------|---------|
| "I can just grep/read it myself" | Possible does not mean cheap. Grepping across many files burns context Gemini would have spent instead. |
| "I already have a mental model of this codebase" | A prior session's model goes stale. Re-verify broad structure through Gemini, then confirm specifics locally. |
| "It's just a few files" | "A few" creeping past three is exactly the threshold for delegating, not for staying direct. |
| "I'll get a faster answer reading it myself" | Faster for Claude's turn, slower for the context budget the rest of the task needs. |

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

Delegate to Codex, by default, any well-defined and bounded coding task such as:

- Writing or reviewing tests for a specific function or class.
- Reviewing a file for bugs, regressions, or security issues.
- Refactoring an isolated unit while preserving behavior.
- Generating boilerplate, configuration files, schemas, or migrations with clear requirements.
- Suggesting a focused implementation for a clearly defined problem.
- Fixing a single, already-identified, narrow issue (e.g., a flagged security finding, a failing test, a specific bug report) — this is a bounded fix even when it touches code Claude just wrote.

**Red flags that mean "delegate, don't go direct":**

| Thought | Reality |
|---------|---------|
| "I already have the fix in my head" | Having the fix is not the same as this being an architecture decision only Claude can make. Hand the implementation to Codex anyway. |
| "It's faster if I just do it" | Faster this one time trades away the habit. The rule is default-delegate, not delegate-when-convenient. |
| "It's a tiny diff" | Tiny bounded diffs are exactly Codex's use case, not an exception to it. |
| "I just found this bug myself, I'll just fix it" | Finding the bug is Claude's job; implementing the fix for a narrow, already-scoped bug is Codex's default job. |

Always provide Codex with explicit context, including relevant files, objectives, constraints, existing conventions, and the expected output.

**Known limitation:** by default, Codex also operates in the current session's project directory. Unlike Gemini, it accepts an explicit working-directory parameter to target a different local repository — but this must be set deliberately; it is not automatic.

Claude must review all Codex output before applying it.

Before accepting a Codex-generated change:

1. Compare the proposed solution with the existing implementation.
2. Verify imports, dependencies, types, APIs, and assumptions.
3. Confirm compatibility with project conventions and tests.
4. Evaluate potential regressions.
5. Execute the relevant tests, linters, build steps, or validations.

Never treat Codex output as automatically correct.

### Playwright MCP

Delegate to Playwright MCP, by default, browser-based validation of web applications, including:

- Reproducing user interface issues and confirming fixes.
- Navigating critical workflows and validating visible application states.
- Filling forms and testing interactive behavior.
- Checking responsive behavior and basic accessibility.
- Inspecting browser console errors and network failures when relevant.
- Capturing visual evidence when useful.
- Performing exploratory validation after frontend changes.

Any change touching a template, view, form rendering, or client-side script is a frontend change for this purpose — run it through Playwright MCP (or another browser-automation tool already active in the session) before reporting the change as working. Passing automated tests is not a substitute: tests verify the code paths they were written for, not that the page renders and behaves correctly for a real user.

**Red flags that mean "delegate, don't go direct":**

| Thought | Reality |
|---------|---------|
| "The tests pass, so it works" | Tests don't execute JavaScript the way a real browser does, and don't catch markup/script errors outside what they assert. |
| "It's a small UI tweak" | Small tweaks are exactly what a quick browser check is cheap enough to cover — size is not the exemption. |
| "I read the template, it looks right" | Looking right in source is not the same as rendering right; script load order and runtime errors only show up in a browser. |
| "I'll trust it and let the user find issues" | The point of this tool is to find them before the user does. |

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