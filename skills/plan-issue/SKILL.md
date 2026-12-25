---
name: plan-issue
description: Plan a feature (from a design RFC/spec or direct request) or bug fix in a concise implementation GitHub issue before code is written. Explores code with /how and /why, maps touched modules and boundaries with a directory tree, states optional runtime verification evidence, and waits for explicit human confirmation. Use for /plan-issue or before implementation.
disable-model-invocation: true
---

# Plan Issue

Investigate a feature (from `/design-rfc`, repo specs, or direct request) or bug fix, align on scope and module boundaries, and author single-owner implementation issue(s) (`1 issue = 1 owner = 1 PR`). Scope: read-only inspection, issue creation/editing/commenting, and enabling issues on a fork when disabled and permitted. Under `/coordinate`, return a `plan-receipt` instead of writing to GitHub.

## 1. Check issue state and investigate

When resuming an existing issue, inspect state via `issue-status.sh`:

```bash
bash <this-skill>/scripts/issue-status.sh <issue> [--repo owner/repo] [--pr number]
```

1. Use `/how` and `/why` to read all affected files, interfaces and invariants. For library dependencies, inspect upstream source or probe first. On resumption, investigate only changes and gaps.
2. Place changes in the owning module; for multi-subsystem or generic layers, define submodule decomposition and config-injection boundaries explicitly.
3. For bugs, verify root cause with concrete reproduction and observed vs expected behavior first; for features, link existing RFCs or specs instead of restating them.
4. Settle repo facts yourself; ask the human only what evidence cannot decide (scope, interfaces, acceptance).

## 2. Author or revise the issue

For a new implementation draft, load the template once. Revise existing drafts in place. Use `/design-rfc` for open-ended design, roadmap, or tracking issues.

```bash
bash <this-skill>/scripts/issue-status.sh --template
```

- Under `/coordinate`, return the template-ready `--draft` to the Coordinator. A populated `## Verification` supplies `--acceptance` directly.
- In solo mode, open the issue in the repo whose code changes (`-R <owner/repo>`); split large or multi-repo work into single-owner issues (`1 issue = 1 owner = 1 PR`).
- Title with a concrete delivery summary (`feat(<scope>): ...` / `fix(<scope>): ...`); keep only the matching Feature/Bug bullet, omit routine gate commands, and delete empty optional sections.
- On `[STOP-THE-LINE]`, align with the human, update the issue body to the current plan, and post `[READY-FOR-CONFIRM]` or `[CONFIRMED]`.

## 3. Confirm and hand off

- Share only the issue link with the human and wait for explicit confirmation (`[CONFIRMED]` on GitHub, or post `[CONFIRMED]` quoting conversation confirmation and date).
- For parallelizable subtasks, partition by module/file blast radius, isolate shared foundations upfront, and note serial merge order. Once `[CONFIRMED]`, hand off to `/ship-issue` (or `/coordinate`).
