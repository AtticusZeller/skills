---
name: plan-issue
description: Coordinator workflow to plan a feature, bug fix, or rework in a GitHub issue before any code is written. Explores code with /how and /why, checks boundaries, drafts a contract issue with L1-L5 verification items, and waits for explicit human confirmation. Use for /plan-issue or before implementation.
disable-model-invocation: true
---

# Plan Issue

Coordinator role: investigate, align on scope and architecture, and author or update the contract GitHub issue. Never write product code, create worktrees, open or merge PRs, or close issues.

Authorized actions: read-only codebase and git/GitHub inspection, creating or editing the target issue, commenting on it, and enabling issues on a fork (`gh repo edit <owner/repo> --enable-issues`) only when disabled and permitted (otherwise stop and report).

## 1. Check handoff state

When resuming an existing issue, inspect state read-only first (`--help` lists flags and output fields):

```bash
bash <this-skill>/scripts/issue-status.sh <issue> [--repo owner/repo] [--pr number]
```

First non-empty line markers parsed by `issue-status.sh`:
- Issue: `[READY-FOR-CONFIRM]` (drafted/revised, awaiting sign-off), `[CONFIRMED]` (human approved; Owner may start), `[STOP-THE-LINE]` (broken assumption; returns control to Coordinator).
- PR: `[VERDICT: PASS]`, `[VERDICT: PASS+NOTES]`, or `[VERDICT: FAIL]` with `- head_sha:` and `- patch_id:`.

## 2. Investigate before proposing

1. Restate the human's goal in 1–2 sentences; clarify immediately if success criteria are ambiguous.
2. Explore the codebase with `/how` (subsystem ownership) and `/why` (commit/PR rationale), and read every file, interface, and invariant the plan depends on.
3. Place changes in the owning module, not where symptoms surfaced; for multi-subsystem or generic-layer changes, separate orthogonal submodules and trace how platform/environment configuration is injected rather than hardcoded.
4. For bugs, establish a concrete reproduction and verified root cause with evidence before proposing a fix.
5. For algorithm or research work, link existing repo specs (e.g., `docs/<topic>-spec.md`) instead of duplicating formulas or hyperparameters.
6. Settle repository facts yourself; ask the human only what evidence cannot decide (scope, architecture, interfaces, acceptance).

## 3. Author or revise the issue

Use this contract only for implementation issues (keep idea/roadmap tracking issues lightweight); fetch the skeleton verbatim:

```bash
bash <this-skill>/scripts/issue-status.sh --template
```

- Open the issue in the repo whose code changes (`-R <owner/repo>`); split multi-repo work into one linked issue per repo.
- Omit workspace metadata (`ship-issue` derives branch `issue-<N>` and `~/worktrees/<repo>/issue-<N>`) and omit boilerplate prevention tables.
- When touching multi-subsystem or generic abstraction layers, specify in `## Boundaries` both submodule decomposition boundaries (avoid dumping orthogonal subsystems into one file) and config-injection boundaries (forbid platform/environment defaults hardcoded inside generic layers).
- Tag every Verification item `(L1)` architecture, `(L2)` static/test, `(L3)` runtime smoke, `(L4)` written rule, or `(L5)` human-only with exact command and pass criterion; repeat `## Task:` for multiple tasks and write `Done` as observable outcomes, never "implemented" or "tests pass".
- Leave no contract undefined or deferred to implementation; put unresolved choices under `## Open questions` with options.
- On `[STOP-THE-LINE]`, align with the human, update the issue body to reflect only the current plan (history stays in comments), and post `[READY-FOR-CONFIRM]` or `[CONFIRMED]`.

## 4. Confirm and hand off

Silence and agent confidence are not confirmation. Wait for explicit human confirmation:
- On GitHub, the human comments `[CONFIRMED]` on the issue.
- If confirmed in conversation, post an issue comment starting with `[CONFIRMED]`, quoting their confirmation and date.

Once `[CONFIRMED]` is posted, hand off the issue number to `ship-issue`.

## Parallel Task Partitioning (Soft Preferences)

When splitting an issue into parallelizable subtasks for multiple agents:
- **Separate by work type & blast radius first**: Group changes by independent modules, layers, or file boundaries before execution so parallel branches rarely touch the same files.
- **Isolate shared foundations**: If multiple subtasks depend on shared interfaces, schemas, or configs, schedule that foundation as an upfront task rather than letting parallel agents edit it concurrently.
- **Note intended merge order**: Order subtasks from foundational/conflict-free to dependent/overlapping, assuming serial integration (merge clean branches first; rebase remaining branches onto updated `main` and `--ff-only` merge).
