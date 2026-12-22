---
name: coordinate
description: Multi-agent Coordinator router that orchestrates workflows through pluggable playbooks and a kickoff-injected worker contract. Keeps the Coordinator as the single human-facing and external publishing boundary while dispatched workers focus on local execution and structured receipts. Use for /coordinate in multi-agent work.
disable-model-invocation: true
---

# Coordinate

Route multi-agent work through a playbook while keeping the Coordinator as the single human-facing voice and external publishing boundary.

## 1. Pick a playbook

| Workflow | When to use | Playbook |
|---|---|---|
| Design-first | The human wants a separately reviewed RFC PR before deciding whether to implement | [playbooks/design-first.md](playbooks/design-first.md) |
| Issue delivery | Investigate, plan, implement, and verify a repo issue or related parallel batch | [playbooks/issue-delivery.md](playbooks/issue-delivery.md) |
| Refactoring | Behavior-preserving structural change with pinned contract, equivalence proof, and reader-load check | [playbooks/refactoring.md](playbooks/refactoring.md) |

Add new coordination modes (such as parallel review, bakeoffs, or experiment loops) by adding one file under `playbooks/` and one row here.

## 2. Worker lifecycle via `handoff.py`

Default to `/orchestration` (Orca workers) for execution and review roles (`Owner`, `Verifier`), falling back to subagents only when Orca is unavailable or for local read-only scouting.

1. **Start a worker**: `python3 scripts/handoff.py dispatch --playbook <pb> --role <role> ... --start`
2. **Resume or follow up in the same thread**: `python3 scripts/handoff.py dispatch --playbook <pb> --role <role> ... --send --to dispatch:<id>`
3. **Escalate a blocker**: `python3 scripts/handoff.py stop-the-line ... --send`
4. **Release after completion**: `orca orchestration worker-release --dispatch <id>`

Use native Orca CLI for anything outside those handoffs.

## 3. Batch related parallel work & guard merges

- **Triage Verifier findings before dispatch**: all Verifier receipts return to the Coordinator first (never forward raw receipts). Route substantiated in-scope defects to the responsible Owner, return disputed blockers to the Verifier with counterevidence (never override an independent `FAIL` to `PASS`), and escalate unresolved contract decisions to the human; keep intermediate rounds off the PR timeline.
- **Batch related parallel work**: group related parallel issues or slices into one batch, integrate the Owners' branches into one combined PR (linking all included issues), and run full checks plus one independent Verifier pass on that batch PR instead of repeating full verification per branch.
- **Guard parallel merges**: when parallel branches target a moving base without CI (or before allocating scarce GPU/hardware runtime), test `git merge-tree --write-tree origin/<base> <head>` with offline gates first; resolve semantic conflicts via `git merge origin/<base>` and normal push (under squash-merge) instead of force-pushing.
- **Retarget stacked PRs before merge**: when a child PR targets a parent PR branch, retarget the child PR to the default base (or merge the parent without `--delete-branch` until retargeted) before deleting the parent branch.

Kickoff-injected worker contract and playbook router pattern adapted from `pstack/skills/poteto-mode/SKILL.md`, `pstack/skills/poteto-mode/worker.md`, and `pstack/skills/poteto-mode/playbooks/refactoring.md` in [cursor/plugins](https://github.com/cursor/plugins) (MIT License, Copyright (c) 2026 Lauren Tan).
