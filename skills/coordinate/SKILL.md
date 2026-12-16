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

- **Group related parallel work into one batch**: preserve standalone single-PR flows, required repo/CI gates, approvals, Verifier independence, Coordinator publication ownership, and existing `handoff.py` receipt formats without adding new machinery.
- **Integrate before shared verification**: let Owners run focused checks and name deferred checks instead of each repeating the full suite; integrate the batch, then dispatch one independent Verifier to review the combined change and cross-branch seams in one shared verification pass.
- **Attribute evidence accurately & reuse valid runs**: attribute findings and verification evidence to each affected revision or PR, reuse valid CI or equivalent same-revision evidence, and never present an integration result as a per-head mandatory check.
- **Target re-verification after fixes**: recheck affected paths by default; expand only when scope, risk, invalid evidence, or mandatory gates require.
- **Guard parallel merges**: when parallel branches target a moving base without CI (or before allocating scarce GPU/hardware runtime), test `git merge-tree --write-tree origin/<base> <head>` with offline gates first; resolve semantic conflicts via `git merge origin/<base>` and normal push (under squash-merge) instead of force-pushing.

Kickoff-injected worker contract and playbook router pattern adapted from `pstack/skills/poteto-mode/SKILL.md`, `pstack/skills/poteto-mode/worker.md`, and `pstack/skills/poteto-mode/playbooks/refactoring.md` in [cursor/plugins](https://github.com/cursor/plugins) (MIT License, Copyright (c) 2026 Lauren Tan).
