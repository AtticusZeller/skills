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

## 2. Kick off and exchange messages via `handoff.py`

Default to `/orchestration` (Orca workers) for execution and review roles (`Owner`, `Verifier`), falling back to subagents only when Orca is unavailable or for local read-only scouting. Render and send all agent-to-agent handoffs (`dispatch`, `delivery-receipt`, `verification-receipt`, `stop-the-line`) through `scripts/handoff.py` (`--help` lists required flags; auto-injects `references/worker.md` kickoff on `dispatch` and maps canonical Orca `--subject`/`--type`/`--outcome`):

```bash
python3 <this-skill>/scripts/handoff.py dispatch --playbook <playbook> --role <role> ... --out /tmp/spec.md
python3 <this-skill>/scripts/handoff.py <subcommand> ... --send [--to dispatch:<id>] [-- <extra-orca-flags>]
```

Pass `--out /tmp/spec.md` to `ORCA orchestration worker-start --spec-file /tmp/spec.md`, or use `--send` for follow-ups and receipts. Keep human-facing Decision Relays in the playbook's `references/*-templates.md`.

Kickoff-injected worker contract and playbook router pattern adapted from `pstack/skills/poteto-mode/SKILL.md`, `pstack/skills/poteto-mode/worker.md`, and `pstack/skills/poteto-mode/playbooks/refactoring.md` in [cursor/plugins](https://github.com/cursor/plugins) (MIT License, Copyright (c) 2026 Lauren Tan).
