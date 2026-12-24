---
name: coordinate
description: Coordinate multi-agent delivery, design or refactoring. Resume existing workers, hand off evidence and own external communication. Use for /coordinate.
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

For multi-owner or multi-round work, keep one compact handoff in the existing private run or task notes. Update it on dispatch and return, including your own probes:

- **Who continues**: issue/slice → responsibility, latest dispatch or agent ID, owning Run, worktree, head, confirmed criteria link and next action. Keep Owners and the independent Verifier available through the fix loop.
- **What remains**: check → scope, tested inputs/revision, environment, executor, running job or result and raw artifact path. Replace superseded entries; retain unresolved failures.

On takeover, read that handoff and the latest delta, refresh mutable state and recover only missing facts. A new Coordinator does not reset assignments. If the original Run owns a thread, route through it where possible; don't assume an ID grants access.

Use `python3 scripts/handoff.py dispatch --playbook <pb> --role <role> ...`:

- **Continue first** with `--send --to dispatch:<id>` (or steer/resume the same subagent), even after completion or window closure. Recover missing IDs via `worker-list`. Send only changes and the next action; omit unchanged `--goal`, `--contract` and limits. Announce contract updates; supply the new brief on a role change. If Orca reports `started_fresh`, restore missing context on the returned dispatch.
- **Start** with `--start` for first assignments, separate parallel work, required independence, explicit fresh starts or confirmed unrecoverable threads. State the reason. A send error alone is not permission to start over; follow `/orchestration` recovery.
- **Assign each check once** across the Coordinator, Owners and Verifier. Before probing or delegating, credit matching results and follow pending jobs to completion instead of launching another copy. Name one executor for each gap before parallel dispatch. Pass each recipient its share of results, in-flight work and gaps via `--evidence` (paths, not raw logs).
- Escalate via `stop-the-line ... --send`. Release kept-open workers via `orca orchestration worker-release --dispatch <id>` when their role is finished.

## 3. Batch related parallel work & guard merges

- **Triage Verifier findings before dispatch**: all Verifier receipts return to the Coordinator first (never forward raw receipts). Send accepted defects to the original Owner with cited evidence: contract and location for static findings, failing case and raw artifact for runtime failures. Return only the fix delta and fresh evidence or counterevidence to the original Verifier; never override an independent `FAIL` to `PASS`. Escalate unresolved contract decisions to the human; keep intermediate rounds off the PR timeline.
- **Batch related parallel work**: group related parallel issues or slices into one batch, integrate the Owners' branches into one combined PR (linking all included issues), and cover combined gates and cross-branch seams in one independent batch review.
- **Guard parallel merges**: when parallel branches target a moving base without CI (or before allocating scarce GPU/hardware runtime), test `git merge-tree --write-tree origin/<base> <head>` with offline gates first; resolve semantic conflicts via `git merge origin/<base>` and normal push (under squash-merge) instead of force-pushing.
- **Retarget stacked PRs before merge**: when a child PR targets a parent PR branch, retarget the child PR to the default base (or merge the parent without `--delete-branch` until retargeted) before deleting the parent branch.

Kickoff-injected worker contract and playbook router pattern adapted from `pstack/skills/poteto-mode/SKILL.md`, `pstack/skills/poteto-mode/worker.md`, and `pstack/skills/poteto-mode/playbooks/refactoring.md` in [cursor/plugins](https://github.com/cursor/plugins) (MIT License, Copyright (c) 2026 Lauren Tan).
