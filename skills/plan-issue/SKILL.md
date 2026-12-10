---
name: plan-issue
description: Plan a feature (from a design RFC/spec or direct request) or bug fix in a concise implementation GitHub issue before code is written. Explores code with /how and /why, maps touched modules and boundaries with a directory tree, states optional runtime verification evidence, and waits for explicit human confirmation. Use for /plan-issue or before implementation.
disable-model-invocation: true
---

# Plan Issue

Investigate a feature (from `/design-rfc`, repo specs, or direct request) or bug fix, align on scope and module boundaries, and author or update single-owner implementation issue(s) (`1 issue = 1 owner = 1 PR`). Scope of this skill: read-only codebase/GitHub inspection, creating or editing the target issue, commenting on it, and enabling issues on a fork (`gh repo edit <owner/repo> --enable-issues`) when disabled and permitted.

## 1. Check issue state

When resuming an existing issue, inspect state read-only first (`--help` lists flags and fields):

```bash
bash <this-skill>/scripts/issue-status.sh <issue> [--repo owner/repo] [--pr number]
```

Markers parsed from the first non-empty comment line: `[READY-FOR-CONFIRM]`, `[CONFIRMED]`, `[STOP-THE-LINE]` on the issue; `[VERDICT: PASS|PASS+NOTES|FAIL]` with `- head_sha:` and `- patch_id:` on the PR.

## 2. Investigate before proposing

1. Explore owning modules with `/how` and `/why` and read every file, interface, and invariant the change depends on.
2. Place changes in the owning module; for multi-subsystem or generic layers, define submodule decomposition and config-injection boundaries explicitly.
3. For bugs, verify root cause with concrete reproduction steps and observed vs expected behavior before proposing a fix; for features, link existing design RFCs or `docs/<topic>-spec.md` instead of restating them.
4. Settle repo facts yourself; ask the human only what evidence cannot decide (scope, interfaces, acceptance).

## 3. Author or revise the issue

Use this template for implementation issues (use `/design-rfc` for open-ended design, roadmap, or tracking issues). Fetch the skeleton verbatim:

```bash
bash <this-skill>/scripts/issue-status.sh --template
```

- Open the issue in the repo whose code changes (`-R <owner/repo>`); split large features or multi-repo work into single-owner issues (`1 issue = 1 owner = 1 PR`).
- Title implementation contract issues with a concrete delivery summary (for example, `feat(<scope>): ...` or `fix(<scope>): ...`), without `[RFC]` prefixes; reserve `[RFC]` and `[RFC / <Topic>]` titles exclusively for `/design-rfc` design, roadmap, and tracking issues.
- Follow the template sections verbatim: keep only the matching Feature or Bug bullet, omit routine gate commands, and delete empty optional sections.
- On `[STOP-THE-LINE]`, align with the human, update the issue body to the current plan only, and post `[READY-FOR-CONFIRM]` or `[CONFIRMED]`.

## 4. Confirm and hand off

- Share only the issue link with the human (omit repeating the issue body in chat) and wait for explicit confirmation (`[CONFIRMED]` on GitHub, or post `[CONFIRMED]` quoting conversation confirmation and date).
- When splitting parallelizable subtasks, separate by module/file blast radius first, isolate shared foundations upfront, and note serial `--ff-only` merge order. Once `[CONFIRMED]`, hand off to `/ship-issue` (or `/coordinate` for multi-agent execution).
