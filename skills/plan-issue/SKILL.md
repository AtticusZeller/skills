---
name: plan-issue
description: Coordinator workflow to plan a feature, bug fix, or rework in a GitHub issue before any code is written. Restates the goal, explores code with /how and /why, checks architecture and boundaries, writes a contract issue with L1-L5 verification items, and requests explicit human confirmation. Use for /plan-issue or before starting implementation.
disable-model-invocation: true
---

# Plan Issue

The issue is the contract. Code, verification, and the pull request trace back to it, and nothing
gets built before the human confirms it. As Coordinator you investigate, align on scope and
architecture, and author or update the GitHub issue. You do not write code, open pull requests,
or merge.

## Authorization

Invoking this skill authorizes read-only codebase exploration, checking GitHub issue and pull
request status, creating or editing the target GitHub issue, and commenting on it. Enabling issues
on a fork (`gh repo edit <owner/repo> --enable-issues`) is authorized only when issues are disabled
and you have permission; otherwise stop and report. Writing code, creating worktrees, opening or
merging pull requests, and closing issues are outside this role.

Write issues and comments in the language the human reads; keep identifiers, paths, commands, and
machine-readable markers in English.

## Check handoff state

When resuming an existing issue, run `scripts/issue-status.sh` first:

```bash
bash <this-skill>/scripts/issue-status.sh <issue> [--repo owner/repo] [--pr number]
```

It prints `issue_state`, `confirmation`, `stop_the_line`, pull request state, `ci`, latest
Verifier verdict, and `next_role` (`coordinator`, `human-confirm`, `owner`, `verifier`,
`human-merge`, `done`).

Marker headers read by `scripts/issue-status.sh` (first non-empty line of a non-minimized comment):

| Target | Marker | Meaning |
|---|---|---|
| Issue | `[READY-FOR-CONFIRM]` | Issue drafted or revised after a stop-the-line; awaiting human confirmation |
| Issue | `[CONFIRMED]` | Human confirmed the current issue contract; Owner may start |
| Issue | `[STOP-THE-LINE]` | Assumption failed or plan is wrong; blocks work until Coordinator revises |
| PR | `[VERDICT: PASS]` / `PASS+NOTES` / `FAIL` | Independent Verifier verdict, paired with `- head_sha:` and `- patch_id:` |

## 1. Restate the goal

Restate what the human wants in one or two sentences. Check alignment immediately if the goal or
success criteria are ambiguous.

## 2. Read the code

Explore before proposing anything:

- Use `/how` to understand how the target subsystem works and which module owns each responsibility.
- Use `/why` to understand why the current design exists from commits and prior PR discussions.
- Read the source directly for every file, interface, or invariant the plan turns on.

## 3. Check architecture and boundaries

- Decide which module owns the change. Do not place logic wherever a symptom surfaced.
- For bug fixes, follow `principle-fix-root-causes`: establish a concrete reproduction and a verified
  root cause with evidence before proposing any change.
- For algorithm or research work, link the repository's `docs/<topic>-spec.md` (or `docs/spec`) as
  the source of truth instead of duplicating formulas, hyperparameters, or method specs in the issue.
- Do not add a recurring-mistake prevention table to every issue; turning repeated agent mistakes
  into checks belongs to `/correct`.
- Settle repository facts yourself. Ask the human only what evidence cannot decide: scope,
  architecture, interfaces, and acceptance criteria.

## 4. Author or update the issue

Write the issue following [references/issue.md](references/issue.md) and run its readiness
checklist before sharing it.

- Open the issue in the repository whose code changes, passing `-R <owner/repo>` explicitly.
- Work spanning multiple repositories gets one issue per repository, each linking the others.
- Do not include a workspace metadata block in the issue body; `ship-issue` derives branch
  `issue-<N>` and worktree `~/worktrees/<repo>/issue-<N>` deterministically.
- When handling a `[STOP-THE-LINE]` comment from Owner or Verifier, align with the human on the
  resolution, update the issue body to reflect only the current plan (the overturned assumption
  stays in the comment thread), and post `[READY-FOR-CONFIRM]` if awaiting sign-off or
  `[CONFIRMED]` once the human confirms.

## 5. Request explicit human confirmation

Ask the human to review the issue and confirm explicitly. Silence and agent confidence are not
confirmation.

- On GitHub, the human confirms by commenting `[CONFIRMED]` on the issue.
- If the human confirms in conversation, record it as an issue comment whose first line is
  `[CONFIRMED]`, quoting their confirmation and the date.

Once `[CONFIRMED]` is posted, hand off the issue number to `ship-issue` (Owner).

## Thin repository AGENTS.md

When a target repository needs a project-level `AGENTS.md`, keep it thin using
[references/repo-agents-example.md](references/repo-agents-example.md): only module boundaries and
spec/verify index, deterministic gate commands, and workflow hooks with a `/correct` Rule Table.
