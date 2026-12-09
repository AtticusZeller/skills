---
name: design-issue
description: Lightweight workflow to create or iterate a GitHub design-discussion issue before implementation planning. Aligns goals, module and interface boundaries, and expected L3 verification evidence without implementation details or gate checklists, then hands off converged decisions to plan-issue. Use for /design-issue.
disable-model-invocation: true
---

# Design Issue

Author or update a lightweight GitHub design-discussion issue to converge on architecture before implementation planning. Never write product code, create worktrees, or open PRs.

## Scope

Cover only the three items needed to align with the human:
1. **Goal & problem**: what capability or change is needed and why now (link existing specs instead of restating them).
2. **Modules & interfaces**: owning modules, subsystem boundaries, public interfaces, and key trade-offs or non-goals.
3. **Expected L3 evidence**: runtime scenarios, metrics, or visual artifacts that will prove the design works.

Keep implementation details, file-by-file change lists, and repo L1–L5 gate commands out of the design issue.

## Workflow

1. Read relevant codebase boundaries (use `/how` or `/why` when helpful) so the proposal rests on verified repo facts.
2. Open or update the design issue in the target repo (`gh issue create` / `gh issue edit` with `-R <owner/repo>`), keeping open choices explicit as options.
3. Iterate in comments or issue edits until the human settles the design.
4. Once converged, hand the design issue link to `/plan-issue` to split it into single-owner implementation contract issue(s) (`1 issue = 1 owner = 1 PR`).
