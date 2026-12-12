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
| Issue delivery | Design, plan, implement, and verify a repo issue through one PR | [playbooks/issue-delivery.md](playbooks/issue-delivery.md) |
| Refactoring | Behavior-preserving structural change with pinned contract, equivalence proof, and reader-load check | [playbooks/refactoring.md](playbooks/refactoring.md) |

Add new coordination modes (such as parallel review, bakeoffs, or experiment loops) by adding one file under `playbooks/` and one row here.

## 2. Dispatch workers via `handoff.py`

Default to `/orchestration` (Orca workers) for execution and review roles (`Owner`, `Verifier`), falling back to subagents only when Orca is unavailable or for local read-only scouting.

Use `scripts/handoff.py` (`--help` lists subcommands and flags) for templated handoffs (worker kickoff via `dispatch --start`, follow-up dispatches via `--send`, receipts, and `[STOP-THE-LINE]`); use native Orca CLI directly for ad-hoc questions, status pings, or replies outside those templates.

Kickoff-injected worker contract and playbook router pattern adapted from `pstack/skills/poteto-mode/SKILL.md`, `pstack/skills/poteto-mode/worker.md`, and `pstack/skills/poteto-mode/playbooks/refactoring.md` in [cursor/plugins](https://github.com/cursor/plugins) (MIT License, Copyright (c) 2026 Lauren Tan).
