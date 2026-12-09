---
name: plan-issue
description: Coordinator workflow to turn converged design decisions into a concise implementation contract GitHub issue before code is written. Explores code with /how and /why, defines module/interface boundaries and L3 evidence requirements, and waits for explicit human confirmation. Use for /plan-issue or before implementation.
disable-model-invocation: true
---

# Plan Issue

Coordinator role: turn converged design decisions (from `/design-issue` or direct request) into single-owner implementation contract issue(s) (`1 issue = 1 owner = 1 PR`). Never write product code, create worktrees, open or merge PRs, or close issues.

Authorized actions: read-only codebase and git/GitHub inspection, creating or editing the target issue, commenting on it, and enabling issues on a fork (`gh repo edit <owner/repo> --enable-issues`) only when disabled and permitted.

## 1. Check handoff state

When resuming an existing issue, inspect state read-only first (`--help` lists flags and fields):

```bash
bash <this-skill>/scripts/issue-status.sh <issue> [--repo owner/repo] [--pr number]
```

Markers parsed from the first non-empty comment line: `[READY-FOR-CONFIRM]`, `[CONFIRMED]`, `[STOP-THE-LINE]` on the issue; `[VERDICT: PASS|PASS+NOTES|FAIL]` with `- head_sha:` and `- patch_id:` on the PR.

## 2. Investigate before proposing

1. Explore owning modules with `/how` and `/why` and read every file, interface, and invariant the change depends on.
2. Place changes in the owning module; for multi-subsystem or generic layers, define submodule decomposition and config-injection boundaries explicitly (forbid hardcoded platform/environment defaults in generic layers).
3. For bugs, verify root cause with a concrete reproduction before proposing a fix; for research/specs, link existing docs instead of duplicating formulas.
4. Settle repo facts yourself; ask the human only what evidence cannot decide (scope, interfaces, acceptance).

## 3. Author or revise the issue

Use this contract only for implementation issues (use `/design-issue` for open-ended design discussions). Fetch the skeleton verbatim:

```bash
bash <this-skill>/scripts/issue-status.sh --template
```

- Open the issue in the repo whose code changes (`-R <owner/repo>`); split large designs or multi-repo work into single-owner issues (`1 issue = 1 owner = 1 PR`).
- Lead with the 3 items the human reads: `## Goal`, `## Design & Boundaries`, and `## L3 Verification` (scenarios and evidence).
- Keep Owner-facing `## Task:` items concise; omit routine repo baseline L1–L5 gate commands (use `**Specialized Gates**` only for task-specific additions or narrowed scope), omit workspace metadata, and write `**Done**` as observable outcomes.
- Put unresolved choices under `## Open questions` with options. On `[STOP-THE-LINE]`, align with the human, update the issue body to the current plan only, and post `[READY-FOR-CONFIRM]` or `[CONFIRMED]`.

## 4. Confirm, report, and hand off

- Wait for explicit human confirmation (`[CONFIRMED]` on GitHub, or post `[CONFIRMED]` quoting conversation confirmation and date).
- **Reporting discipline**: before assignment, report only the issue link (do not repeat the issue body in chat); after assignment, report only Owner run state or blockers.
- When splitting parallelizable subtasks, separate by module/file blast radius first, isolate shared foundations upfront, and note serial `--ff-only` merge order. Once `[CONFIRMED]`, hand off the issue number to `/ship-issue`.
