---
name: ship-issue
description: Owner workflow to implement a confirmed GitHub issue in a dedicated worktree and drive one pull request to ready state. Creates branch issue-N and worktree via start-task.sh without editing the issue, runs repo L1-L3 baseline gates silently, opens a concise architecture-level PR summary, babysits CI, and returns a 3-5 line handoff card. Use for /ship-issue on a confirmed issue.
disable-model-invocation: true
---

# Ship Issue

**1 issue = 1 owner = 1 pull request.** Owner role: implement a confirmed issue in a dedicated worktree, pass baseline gates, and drive one PR to ready state. **Never self-verify** (never post `[VERDICT: ...]`), **never self-merge**, and **never edit the issue body**.

Authorized actions: create/reuse branch `issue-<N>` and its worktree, push `issue-<N>` to the matched remote, create/edit/mark-ready the PR, and comment on the issue and PR. Merging, pushing to base, editing the issue body, closing issues, and deleting remote branches require explicit human instruction.

## 1. Check entry gate and create worktree

Read the issue as JSON (`--comments` alone drops the body on non-TTY):

```bash
gh issue view <issue> -R <owner/repo> --json title,state,body,comments
```

Enter only when the issue is `OPEN`, has `[CONFIRMED]`, and has no open `[STOP-THE-LINE]`; otherwise stop and hand back to `/plan-issue` or the human.

From a checkout of that repo, create or reuse the worktree (`--help` lists flags and fields):

```bash
bash <this-skill>/scripts/start-task.sh <issue> [--repo owner/repo] [--dir path] [--base branch]
```

Work strictly inside the printed `worktree`. After the first commit and push (`git push -u <remote> issue-<N>`), open a draft PR using the verbatim PR template:

```bash
bash <this-skill>/scripts/start-task.sh --template
```

## 2. Implement and stop the line when needed

- Implement every task item strictly inside confirmed scope; fix root causes and never weaken tests or silence checks.
- **Stop the line** if an assumption fails, a contract is undefined, or base changes invalidate the plan: halt affected items, post `[STOP-THE-LINE]` on the issue using [agent-handoff.md](../plan-issue/references/agent-handoff.md), and wait for Coordinator + human to re-post `[CONFIRMED]`.

## 3. Run baseline gates silently

Run target-repo `AGENTS.md` L1–L3 gates (or the confirmed issue's narrowed scope) in order and stop at the first failure. Passing gates need no pasted logs; report details only on failure, deviation, or narrowed scope.

Optional repo hooks (skip if absent):
- **`repo-docs`**: sync allowlisted docs and run its check in the final commit before marking ready.
- **`show-me-your-work`**: keep uncommitted `$(git rev-parse --absolute-git-dir)/decisions.tsv` locally; distill `## Decisions` and cross-model `## Attention` (`reviewed by <model>`) into the PR body.

## 4. Update PR, babysit CI, and hand off

1. Update the PR body (`gh pr edit <pr> -R <owner/repo> --body-file <file>`) with a high-level `## Summary` (architecture impact and shipped capability), `Head SHA` + gate pass status (no L1–L4 command log dumps, no generic L5 diff-review section), and `## Risks / Not Proven` (`None.` when clean). Refresh after every push.
2. Push the final head SHA, mark ready (`gh pr ready <pr> -R <owner/repo>`), rebase onto `<remote>/<base>` if required, and babysit CI until green.
3. Hand off to independent `/verify-pr` (unless explicitly waived by the human) and resolve confirmed findings.
4. **Completion handoff**: output only the 3–5 line Completion Card from [agent-handoff.md](../plan-issue/references/agent-handoff.md) (omit implementation steps) so Coordinator can relay it directly to the human.
