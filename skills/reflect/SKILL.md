---
name: reflect
description: Distil durable lessons from the current conversation into the source of the skills it used, delete prose rules now enforced by checks, and open issues for checkable backlog items. Proposes every edit for approval, then edits the skill's source repository on a branch and opens a draft pull request; never edits installed copies. Use for /reflect or when the human says reflect.
disable-model-invocation: true
---

# Reflect

Distil what this conversation learned that a future agent should know, and write it into the skill
or instruction file that should have carried it. Always edit the skill's source repository, never
an installed copy, so the next install propagates the fix.

## 1. Review this conversation

Inspect only the current conversation for:

- corrections the human gave;
- commands, flags, or quirks discovered by trial;
- context the human supplied that the agent could have fetched itself;
- checks skipped, or run on a stand-in instead of the real artifact;
- skills that should have fired and did not;
- written rules the agent broke, or that a check now enforces.

## 2. Filter and route

Keep a finding only if it will still hold in six months, changes what a future agent does, and
routes to a skill used or an agent instruction file. Read the target first; drop duplicates already
stated clearly, one-off details, and drifting facts (SHAs, versions, counts).

- **Checkable or enforceable** (lint, script, test, validator): send to the backlog, not prose.
- **Rule now enforced by a check**: propose deleting it, or shortening it to a pointer to that
  check.
- **Skill that missed a trigger**: tune its description (for manual-only skills, whose description
  stays hidden from the model, propose a routing line in the agent instruction file instead).

## 3. Target repository

- **Personal skill** (`source: personal` in the personal skills source repo named in global
  instructions, such as `~/dev/skills`): edit via that repository's `AGENTS.md` workflow.
- **Repo-owned skill** (under `.agents/skills/` or `.claude/skills/`, not in `skills-lock.json`):
  edit via the current repository's flow (`plan-issue`, `ship-issue`, `verify-pr` when used).
- **Third-party skill** (any other `source`, or listed in `skills-lock.json`): do not edit locally;
  write the proposed upstream change in your reply.

Never edit installed copies under `~/.agents/skills`, `~/.claude/skills`, `~/.codex/skills`,
`~/.gemini/config/skills`, `~/skillsets/*/`, or lock-installed repo skills.

## 4. Propose and wait

Present four lists with exact target paths, then wait for approval (which may be partial):

- **Accepted:** problem, proposed edit, target file.
- **Deletions:** prose rules now enforced by checks, naming each check.
- **Rejected:** dropped findings with reasons.
- **Backlog:** checkable items to open as GitHub issues, naming the needed check.

## 5. Apply

For approved personal-skill edits: read `AGENTS.md`, fetch `origin`, branch and worktree from
`origin/main`, apply the edits, run every validation named in `AGENTS.md`, commit, push, and open a
draft pull request listing each edit and its source finding. Never push to `main` or merge. Apply
current-repo edits via its own flow. Open GitHub issues for approved backlog items in the
repository whose code changes; keep third-party proposals in your reply unless asked to file them.

## Reply

Report the four lists, draft pull request URLs, and opened issue URLs.

---

Adapted from `pstack/skills/reflect` in [cursor/plugins](https://github.com/cursor/plugins) (MIT License, Copyright (c) 2026 Lauren Tan).
