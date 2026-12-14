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

1. Explore owning modules with `/how` and `/why` and read every file, interface, and invariant the change depends on; when relying on third-party libraries, inspect upstream source or probe first.
2. Separate verified root-cause facts from unverified hypotheses, check whether existing project boundaries or RFCs exclude the work (recommend no-issue when so), and compare simpler alternatives before locking a design.
3. Place changes in the owning module; for multi-subsystem or generic layers, define submodule decomposition and config-injection boundaries explicitly, and write falsifiable acceptance criteria.
4. For bugs, verify root cause with concrete reproduction and observed vs expected behavior first; for features, link existing RFCs or specs instead of restating them.
5. Settle repo facts yourself; ask the human only what evidence cannot decide (scope, interfaces, acceptance).

## 2. Author or revise the issue

Fetch the implementation template verbatim (use `/design-rfc` for open-ended design, roadmap, or tracking issues):

```bash
bash <this-skill>/scripts/issue-status.sh --template
```

- Open the issue in the repo whose code changes (`-R <owner/repo>`); split large or multi-repo work into single-owner issues (`1 issue = 1 owner = 1 PR`).
- Title with a concrete delivery summary (`feat(<scope>): ...` / `fix(<scope>): ...`); keep only the matching Feature/Bug bullet, omit routine gate commands, and delete empty optional sections.
- On `[STOP-THE-LINE]`, align with the human, update the issue body to the current plan, and post `[READY-FOR-CONFIRM]` or `[CONFIRMED]`.

## 3. Confirm and hand off

- Share only the issue link with the human and wait for explicit confirmation. Record `[CONFIRMED]` as a standalone GitHub issue comment whose first line is `[CONFIRMED]` (quoting conversation confirmation and date when confirmed in chat; never embed it inside the issue body) so `issue-status.sh` recovers state cleanly.
- For parallelizable subtasks, partition by module/file blast radius, isolate shared foundations upfront, and note serial merge order. Once `[CONFIRMED]`, hand off to `/ship-issue` (or `/coordinate`).
