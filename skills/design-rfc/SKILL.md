---
name: design-rfc
description: Lightweight workflow to create or iterate a GitHub design RFC, roadmap, or tracking issue before implementation planning. Enforces the [RFC] title prefix, aligns goals, module and interface boundaries, and expected verification evidence without implementation details or gate checklists, then hands off converged decisions to plan-issue. Use for /design-rfc.
disable-model-invocation: true
---

# Design RFC

Author or update a lightweight GitHub design RFC, roadmap, or tracking issue to align on architecture and verification goals before implementation planning.

## Title & Labels

- Start every design RFC, roadmap, or tracking issue title with `[RFC]` or `[RFC / <Topic>]` (for example, `[RFC] <summary>`, `[RFC / Roadmap] <summary>`, or `[RFC / Track 1] <summary>`) so design and tracking issues stay distinct from single-owner `/plan-issue` implementation issues.
- When updating an existing design, roadmap, or tracking issue that lacks this prefix, normalize its title (`gh issue edit --title`) to start with `[RFC]` or `[RFC / <Topic>]`.
- Optionally apply the `rfc` GitHub label when that label exists in the target repository (`--label rfc` on create or `--add-label rfc` on edit).

## Scope

Cover only the three items needed to align with the human:
1. **Goal & problem**: what capability or change is needed and why now (link existing specs instead of restating them).
2. **Modules & interfaces**: owning modules, subsystem boundaries, public interfaces, and key trade-offs or non-goals.
3. **Expected verification evidence**: runtime scenarios, metrics, or visual artifacts that will prove the design works (or `N/A` if not needed).

Keep implementation details, file-by-file change lists, and repo gate commands out of the design RFC.

## Workflow

1. Read relevant codebase boundaries (use `/how` or `/why` when helpful) so the proposal rests on verified repo facts.
2. Open or update the RFC issue in the target repo (`gh issue create` / `gh issue edit` with `-R <owner/repo>`), applying the `[RFC]` or `[RFC / <Topic>]` title prefix (and optional `rfc` label) and keeping open choices explicit as options.
3. Iterate in comments or issue edits until the human settles the design.
4. Once converged, hand the RFC link to `/plan-issue` to split it into single-owner implementation contract issue(s) (`1 issue = 1 owner = 1 PR`).
