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
| Issue delivery | Investigate, plan, implement, and verify a repo issue through one PR | [playbooks/issue-delivery.md](playbooks/issue-delivery.md) |
| Refactoring | Behavior-preserving structural change with pinned contract, equivalence proof, and reader-load check | [playbooks/refactoring.md](playbooks/refactoring.md) |

Add new coordination modes (such as parallel review, bakeoffs, or experiment loops) by adding one file under `playbooks/` and one row here.

## 2. Dispatch and retain workers via `handoff.py`

Default to `/orchestration` (Orca workers) for execution and review roles (`Owner`, `Verifier`), falling back to subagents only when Orca is unavailable or for local read-only scouting.

Use `scripts/handoff.py` for worker kickoffs (`dispatch --start`) and same-thread follow-ups (`dispatch --send --to dispatch:<id>`). For `issue-delivery` `plan-issue`, `--start` automatically passes `--keep-open` so the same Owner stays alive across human confirmation; release kept-open workers via `orca orchestration worker-release --dispatch <id>` once merged, closed, or abandoned. Use native Orca CLI for anything outside those handoffs.

## 3. Guard parallel merges

When parallel branches target a moving base without CI (or before allocating scarce GPU/hardware runtime), test `git merge-tree --write-tree origin/<base> <head>` with offline gates first; resolve semantic conflicts via `git merge origin/<base>` and normal push (under squash-merge) instead of force-pushing.

Kickoff-injected worker contract and playbook router pattern adapted from `pstack/skills/poteto-mode/SKILL.md`, `pstack/skills/poteto-mode/worker.md`, and `pstack/skills/poteto-mode/playbooks/refactoring.md` in [cursor/plugins](https://github.com/cursor/plugins) (MIT License, Copyright (c) 2026 Lauren Tan).
