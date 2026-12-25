---
name: design-rfc
description: Lightweight workflow to draft or iterate a local architecture RFC under docs/rfcs/ before implementation planning. Aligns goals, module and interface boundaries, trade-offs, and verification goals under repo-docs' RFC contract, then hands off converged decisions to plan-issue. Use for /design-rfc.
disable-model-invocation: true
---

# Design RFC

Draft or update a local architecture RFC under `docs/rfcs/*-rfc.md` to align with the human on architecture and verification goals before implementation planning.

## Scope

Cover only the design-level items needed to align with the human:
1. **Goal & problem**: what capability or change is needed and why now (link existing RFCs or specs instead of restating them).
2. **Modules & interfaces**: owning modules, subsystem boundaries, public interfaces, core models or formulas, and key trade-offs or non-goals.
3. **Expected verification evidence**: runtime scenarios, metrics, or visual artifacts that will prove the design works (or `N/A` if not needed).

Follow the [RFC contract](../repo-docs/references/rfc-contract.md) and [judgment attribution rules](../repo-docs/references/judgment-attribution.md) for document boundaries, in-place revisions, stable anchors, and source attribution (distinguishing facts, human decisions/judgments, agent inferences, and unverified proposals).

## Workflow

1. Read relevant codebase boundaries (use `/how` or `/why` when helpful) so the proposal rests on verified repo facts.
2. Inspect `docs/.docs-allowlist` and existing `docs/rfcs/*-rfc.md`. Create the next numbered file (`docs/rfcs/NNNN-<topic>-rfc.md`) or revise the owning RFC in place (add `rfcs/*-rfc.md` to `docs/.docs-allowlist` if the repository uses one and lacks it).
3. Iterate directly on the local RFC with the human until open choices settle, keeping unresolved options explicit and attributed.
4. Run repository doc checks (`check-docs.sh` when present), then hand the converged RFC path to `/plan-issue` to split it into single-owner implementation issues.
