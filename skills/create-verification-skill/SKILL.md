---
name: create-verification-skill
description: Generate a repository-local runtime verification skill, named verify- plus the repository name, that launches real entry points or services, drives representative scenarios, captures quantitative and visual evidence, and cleans up safely. Use for /create-verification-skill or when a repository lacks scripted runtime verification.
disable-model-invocation: true
---

# Create a Verification Skill

Give a repository a repeatable, cold-reader runtime verification skill (`verify-<repo>`) that
`ship-issue` and `verify-pr` can discover and run.

## 1. Survey the repository (read-only)

Inspect the codebase without editing files; ask only what cannot be observed:
- **Surface & topology:** entry points (robotics/sim, ML/perception, CLI/API, web UI), local vs remote hosts, virtualenvs, and multi-service dependencies.
- **Launch & isolation:** documented startup, ready signals, ports, GPU/disk/state isolation, and staged-code import verification (`module.__file__` / binary path).
- **Scenarios & evidence:** representative happy, randomized/multi-seed, and negative/boundary cases; metrics and visual/trace artifacts; offline vs live/GPU separation. Note any broken base startup to fix first.

## 2. Confirm issue and enter worktree

Do not write files before confirmation. File a contract issue via `plan-issue` covering
`verify-<repo>` (and any base fixes), wait for confirmation, then work in its `ship-issue` worktree.

## 3. Author `verify-<repo>`

Write `.agents/skills/verify-<repo>/SKILL.md` (`name: verify-<repo>`, `description`) + `agents/openai.yaml` (implicit invocation enabled), and symlink `.claude/skills/verify-<repo> -> ../../.agents/skills/verify-<repo>`. Consult [references/runtime-surfaces.md](references/runtime-surfaces.md) and include five grounded sections (no placeholders):

1. **Environment & Launch:** host/venv setup, startup order, usable-ready signals, staged-code check.
2. **Doctor:** read-only preflight check (versions, assets, GPU/disk, ports, exclusive lock), run before driving and after any failure.
3. **Scenarios:** give concrete commands for an author regression suite and a separate verifier suite targeting uncovered behavior, negative/boundary probes, and unseen held-out tasks. Split into `scenarios/*.md` only when needed.
4. **Evidence:** keep each run's metrics, raw logs, doctor output, side-effect checks, and applicable keyframes/traces in a git-ignored path surviving cleanup. For expensive/scarce runs, record the full `head_sha` actually exercised and map each covered scenario to its local raw artifact paths; distinguish offline mocks from live GPU/hardware evidence.
5. **Cleanup:** stop only PIDs started by this run (never by process name), verify zero leftover processes/ports/scratch files, and keep evidence intact.

## 4. Prove end to end and deliver

Run one full pass (launch, doctor, one representative scenario, evidence check, cleanup, confirm evidence survives and zero leaked processes/ports). Never treat an unexecuted skill as done; list any unexercised target or stand-in gap, then deliver via `ship-issue` and `verify-pr`.

---

Adapted from `pstack/skills/create-verification-skill` in [cursor/plugins](https://github.com/cursor/plugins) (MIT License, Copyright (c) 2026 Lauren Tan).
