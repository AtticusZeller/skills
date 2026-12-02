---
name: correct
description: Turn recurring agent mistakes in a repository into checks that make them impossible. Mines history for mistake classes, picks the strongest layer that stops each (architecture, types/lint/tests, runtime, written rule, human), and files a guardrail issue through plan-issue for delivery via ship-issue and verify-pr; nothing changes in code until the human confirms. Use for /correct or when the human corrects a repeated mistake.
disable-model-invocation: true
---

# Correct

When agents repeat the same mistake in a repository, change the repository so the next agent cannot
make it. Written reminders do not qualify. Design for a contributor who reads only opened files,
copies the nearest example, and stops at the first version that runs.

`/correct` is the dedicated ratchet for recurring mistake classes; regular feature issues omit the
prevention table. Produce a guardrail issue via `plan-issue`, wait for human confirmation, then
hand delivery to `ship-issue` and independent verification to `verify-pr`. Do not edit code, rules,
or checks before confirmation.

## 1. Collect evidence and group classes

Inspect `git log` (reverts, fixups), PR and issue review comments (`gh`), agent instruction files
(`AGENTS.md`, `CLAUDE.md`) and their rule table, workaround/`KEEP:` comments, and any correction
the human just gave.

A mistake class is one kind of error, not one bug. It qualifies after two occurrences, or one
occurrence when an unenforced rule already forbids it. Cite every occurrence with a commit SHA, PR
or issue link, or reproduction.

## 2. Pick the strongest layer

Work down `L1`–`L5` and stop at the first layer that works (see
[references/mechanisms.md](references/mechanisms.md)):

- **L1 architecture:** make the mistake impossible to write (single owner, single path, real
  boundaries, derived lists, no dead paths to copy).
- **L2 types, lint, tests:** static type error, lint or import rule naming the replacement (ratchet
  if widespread), or behavior tests through public entry points.
- **L3 runtime:** smoke run, `verify-<repo>`, startup validation, or runtime boundary assertion.
- **L4 written rule:** judgment calls no check can decide.
- **L5 human:** hardware, credentials, or taste.

## 3. File the guardrail issue

File via `plan-issue` with a prevention table (`## 这类错误由什么来防止` in Chinese issues):

- One row per class, ordered by frequency (plan one commit per class): evidence, `L1`–`L5`
  mechanism, and what rules out each stronger layer for `L2`–`L5`.
- Matching `Change` and `Verification` items per class. Prove each new check by reintroducing only
  the old wrong behavior (see "Prove the check" in
  [references/mechanisms.md](references/mechanisms.md)).
- Inline exceptions carry a reason, expiry date, and approver recorded on the issue. Split issues
  when classes need different owners or reviewers.

Stop and wait for confirmation before invoking `ship-issue` and `verify-pr`.

## 4. Gate and rule table

Every new check runs inside the repository's single local check command (add one if absent; mirror
it in CI when present). Every local check report in the PR or reply must state **what specific
behavior or invariant each check verified**, not just command names and exit codes.

Keep one `Rule | Enforced by` table in the agent instruction file (`Enforced by` names the check,
`judgment (L4)`, or `human (L5)`): delete `L1` rows, shorten newly enforced rules to check
pointers, keep only `L4` prose, and leave correction history in GitHub issues and PRs.

## Mid-task corrections and reply

- In-scope mistake: fix on the current branch. Out-of-scope: record as evidence on the current or a
  new issue; do not patch quietly. Broken unenforced rule: treat as a repeat and propose an `L1`–`L3`
  issue.
- Reply with each mistake class, its evidence, chosen layer, why stronger layers fail, and the
  issue URL.

---

Adapted from `pstack/skills/correct` in [cursor/plugins](https://github.com/cursor/plugins) (MIT License, Copyright (c) 2026 Lauren Tan).
