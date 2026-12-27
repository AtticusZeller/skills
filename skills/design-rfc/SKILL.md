---
name: design-rfc
description: Lightweight workflow to draft or revise an architecture RFC under docs/rfcs/ before implementation planning. Discusses the draft in chat under repo-docs' RFC contract, writes approved text to docs/rfcs/, and hands off the converged RFC to plan-issue. Use for /design-rfc.
disable-model-invocation: true
---

# Design RFC

Draft or revise an architecture RFC under `docs/rfcs/*-rfc.md` by discussing the draft in chat first and writing the approved text only after approval, before implementation planning.

Follow the [RFC contract](../repo-docs/references/rfc-contract.md).

## Workflow

1. Read relevant codebase boundaries (use `/how` or `/why` when helpful) so the proposal rests on verified repo facts.
2. Inspect `docs/.docs-allowlist` and existing `docs/rfcs/*-rfc.md` to identify the next numbered file (`docs/rfcs/NNNN-<topic>-rfc.md`) or the owning RFC to revise in place.
3. Draft and iterate the RFC in chat with the user until the design is agreed.
4. After explicit approval, write the approved text to the target RFC path (and add `rfcs/*-rfc.md` to `docs/.docs-allowlist` if the repository uses one and lacks it).
5. Run repository doc checks (`check-docs.sh` when present), then hand the converged RFC path to `/plan-issue` to split it into single-owner implementation issues.
