---
name: correct
description: Turn the mistakes agents keep repeating in a repository into checks that make them impossible. Mines history for mistake classes, picks the strongest layer that can stop each one (architecture, types and lint and tests, runtime, written rule, human), and files them as a guardrail issue through plan-issue for delivery via ship-issue and verify-pr; nothing changes in code until the human confirms. Use for /correct, or when the human corrects an agent for a mistake that has happened before.
disable-model-invocation: true
---

# Correct

When the human corrects agents in a repository for the same kind of mistake more than once, the
fix is to change the repository so the next agent cannot make it. Written reminders do not
qualify. Plan for a contributor who reads only the files it opened, copies the nearest example,
and stops at the first version that runs. A change that looks right from one file should then be
right for the whole repository.

`/correct` is the dedicated ratchet for recurring mistake classes. Regular feature issues do not
carry a mandatory prevention table; only guardrail issues produced by `/correct` do.

This skill produces a guardrail issue through `plan-issue` (its issue format and human
confirmation). Once confirmed, delivery goes through `ship-issue` (worktree, implementation,
local check command, draft pull request) and `verify-pr` (independent verification and review).
Do not edit code, rules or checks before the human has confirmed that issue.

## 1. Collect the evidence

Read before you group anything:

- `git log` and reverts (`git log -i --grep=revert`), and commits that fix a previous commit.
- Review comments on merged and closed pull requests, and comments on issues
  (`gh pr list --state all`, `gh api repos/<owner>/<repo>/pulls/<n>/comments`, `gh issue view <n> --comments`).
- The agent instruction files (`AGENTS.md`, `CLAUDE.md`) and their rule table, if one exists.
- Code comments that justify a workaround, and `KEEP:` comments.
- The correction the human just gave, if this run was triggered by one.

## 2. Group into mistake classes

A mistake class is one kind of error, not one bug. It qualifies once it has happened twice. It
also qualifies when it has happened once and the rule table already has a rule against it that
nothing enforces: that counts as a repeat. Cite each occurrence with a commit SHA, a pull request
or issue comment link, or a reproduction.

## 3. Pick the layer for each class

Try the layers from the strongest down and stop at the first one that works. These five layers
(`L1`–`L5`) structure the prevention table in a `/correct` guardrail issue:

1. **L1 architecture.** Make the mistake impossible to write. Give each piece of state a single
   owner and each task a single supported path. Hide internals so that the wrong import fails.
   Derive lists that are now synchronised by hand from one source. Delete old paths and dead code
   that an agent would copy.
2. **L2 types, lint, tests.** Make the bad state a type error. If wrong code still type-checks,
   add a lint, banned-API or import-contract rule whose error message names the file, type or
   function to use instead. If the pattern is already widespread, ratchet: fail only on new
   occurrences. Add tests that check behaviour, and fix or delete tests that keep passing when the
   behaviour breaks or fail when only internals change.
3. **L3 runtime.** A smoke run, the repository's `verify-<repo>` skill, startup validation, or an
   assertion in the running process.
4. **L4 written rule.** Use this only for judgment calls that no check can decide.
5. **L5 human.** Use this for what no tool reaches: real hardware, credentials, taste.

Mechanisms that fit Python and PyTorch repositories are listed in
[references/mechanisms.md](references/mechanisms.md).

## 4. File the issue

File the guardrail issue with `plan-issue` and include a prevention table for the mistake classes
found (regular feature issues omit this section). In a Chinese issue the section is called
`## 这类错误由什么来防止`.

- Each mistake class gets one row in that section's table. The row gives the evidence, the layer
  tag `L1`–`L5` with its mechanism, and, for L2–L5, what rules out each stronger layer.
- Each row has a `Change` item and a `Verification` item with the same tag. For a new check, the
  verification reintroduces only the old wrong behaviour, keeps the check, and shows the failure
  coming from that check; then it passes on the fixed code. See "Prove the check" in
  [references/mechanisms.md](references/mechanisms.md).
- Order the classes by frequency. Plan one commit per class.
- An exception to a new check stays on the offending line, with a reason, an expiry date and the
  human who approved it. The approval is recorded on the issue.
- If several classes need different owners or reviewers, write several issues.

Then stop and ask the human to confirm, as `plan-issue` requires. Once the human confirms, hand
implementation to `ship-issue` and independent verification to `verify-pr`.

## 5. The gate

Every new check runs inside the repository's single local check command, the one `ship-issue` and
`verify-pr` run (tests, then lint and type checks, then smoke or `verify-<repo>`). If the
repository has no such command, the issue adds one. When CI exists, CI runs the same command.
Without CI, that local command is the gate, and the pull request records its output at the head
commit.

## 6. Keep the rule table

The agent instruction file keeps one table with the columns `Rule` and `Enforced by`. The
`Enforced by` cell names a command, test, lint rule or runtime check, or says `judgment (L4)` or
`human (L5)`.

- When a class is fixed at L1, delete its row, because the mistake can no longer happen.
- When a check now enforces a rule, shorten the rule to a pointer to that check. The check's error
  message carries the fix.
- Only L4 rows stay as prose rules.
- Correction history stays in GitHub issues and pull requests, never in the repository.

## When the human corrects you mid-task

- If the mistake is inside the current issue's scope, fix it on the current branch.
- If the mistake is outside that scope, record the class and the correction as evidence in a
  comment on the current issue, or in a new issue. Do not patch it quietly.
- If the rule table already lists the rule and nothing enforces it, treat it as a repeat. Propose
  an L1–L3 fix in an issue and wait for confirmation.

## Reply

Report each class with its evidence, the layer chosen, and why each stronger layer did not work.
Include the issue URL.

---

Adapted from `pstack/skills/correct` in [cursor/plugins](https://github.com/cursor/plugins) (MIT License, Copyright (c) 2026 Lauren Tan).
