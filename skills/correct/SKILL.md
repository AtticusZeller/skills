---
name: correct
description: Turn recurring agent mistakes in a repository into checks that make them impossible. Mines history for mistake classes, picks the strongest layer that stops each (architecture, types/lint/tests, runtime, written rule, human), and files a guardrail issue through plan-issue for delivery via ship-issue and verify-pr; nothing changes in code until the human confirms. Use for /correct or when the human corrects a repeated mistake.
disable-model-invocation: true
---

# Correct

When agents repeat a mistake, change the repo so the next agent cannot make it. Design for a
contributor who reads only opened files, copies the nearest example, and stops once it runs.

`/correct` is the dedicated ratchet for recurring mistake classes. File a guardrail issue via
`plan-issue`, wait for human confirmation, then deliver via `ship-issue` and verify via
`verify-pr`. Do not edit code, rules, or checks before confirmation.

## 1. Collect evidence and group classes

Inspect `git log` (reverts, fixups), PR/issue reviews (`gh`), `AGENTS.md`/`CLAUDE.md`, workaround
comments, and the human's latest correction. A mistake class qualifies after two occurrences, or
one occurrence when an unenforced rule already forbids it. Cite each occurrence (commit, PR/issue,
or repro).

## 2. Pick the strongest layer

Work down `L1` architecture → `L2` types/lint/tests → `L3` runtime → `L4` written rule → `L5`
human, stopping at the first layer that works. Decide what invariant to stop, then pick a standard
mechanism from [references/mechanisms.md](references/mechanisms.md) instead of custom scripts.

## 3. File the guardrail issue

File via `plan-issue` with a prevention table (`## 这类错误由什么来防止` in Chinese issues): one
row per class (evidence, layer, why stronger layers fail), plus matching `Change` and
`Verification` items (one commit per class). Prove every new check fails on the mistake it stops
(see [references/mechanisms.md](references/mechanisms.md)). Inline exceptions need a reason, expiry,
and approver. Stop and wait for confirmation.

## 4. Gate, rule table, and reply

Wire new checks into the repo's single local check command (and CI when present); report the
specific invariant each check verified. Keep one `Rule | Enforced by` table in
`AGENTS.md`/`CLAUDE.md` — drop `L1` rows, shorten enforced rows to check pointers, keep `L4` prose
only.

- Mid-task: fix in-scope mistakes on the current branch; record out-of-scope repeats on an issue.
- Reply with each mistake class, its evidence, chosen layer, why stronger layers fail, and issue URL.

---

Adapted from `pstack/skills/correct` in [cursor/plugins](https://github.com/cursor/plugins) (MIT License, Copyright (c) 2026 Lauren Tan).
