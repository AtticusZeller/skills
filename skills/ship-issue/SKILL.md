---
name: ship-issue
description: Implement a confirmed GitHub issue in a dedicated worktree and drive one pull request (or pushed branch receipt when dispatched under /coordinate) to ready state. Creates branch issue-N and worktree via start-task.sh, runs repo baseline checks silently, opens a concise architecture-level PR summary in solo mode, and babysits CI. Use for /ship-issue on a confirmed issue.
disable-model-invocation: true
---

# Ship Issue

**1 issue = 1 owner = 1 pull request.** Implement a confirmed issue in a dedicated worktree, pass repo baseline checks, and deliver one ready PR (when dispatched under `/coordinate`, follow its kickoff worker contract to return a Delivery Receipt instead of writing to GitHub). Merging, pushing to base, editing the issue body, and closing issues remain with the human.

## 1. Check entry gate and create worktree

Fetch the issue (`gh issue view <issue> -R <owner/repo> --json title,state,body,comments`). Proceed when the issue is `OPEN`, has `[CONFIRMED]`, and has no open `[STOP-THE-LINE]`; otherwise hand back to `/plan-issue` or the human.

From a checkout of that repo, create or reuse the worktree and fetch the PR template (`--help` lists flags):

```bash
bash <this-skill>/scripts/start-task.sh <issue> [--repo owner/repo] [--dir path] [--base branch]
bash <this-skill>/scripts/start-task.sh --template
```

Work strictly inside the printed `worktree`.

## 2. Implement and escalate broken assumptions

- Implement every task item strictly inside confirmed scope and fix root causes cleanly.
- If an assumption fails, a contract is undefined, or base changes invalidate the plan, halt affected items and escalate with `[STOP-THE-LINE]` (blocked items, observed evidence, options) before resuming.

## 3. Run baseline gates silently

Run target-repo `AGENTS.md` gates (static checks, automated tests, and runtime smoke, or the confirmed issue's narrowed scope) in order and stop at the first failure. Passing checks stay silent (`Repo checks: PASS` with no parenthetical list); record any failure, deviation, or narrowed scope only under `## Risks / Not Proven`.

For each expensive or scarce runtime run, test a clean commit and record its full `head_sha`, the scenarios exercised, and their local raw artifact paths (metrics, logs, doctor output, keyframes as applicable). Keep those artifacts available for review and report the paths with their original SHA even if the branch advances.

Optional repo hooks (skip if absent):
- **`repo-docs`**: sync allowlisted docs and run its check in the final commit before marking ready.
- **`show-me-your-work`**: keep uncommitted `$(git rev-parse --absolute-git-dir)/decisions.tsv` locally; distill `## Decisions` and cross-model `## Attention` (`reviewed by <model>`) into the PR body.

## 4. Push, publish PR (solo mode), and answer verification

1. Push `issue-<N>` (`git push -u <remote> issue-<N>`).
2. In solo mode (no Coordinator), open/update the PR (`gh pr create` / `gh pr edit`) using the verbatim PR template, mark ready (`gh pr ready`), rebase onto `<remote>/<base>` if required, and babysit CI until green. Refresh `Head SHA` after every push.
3. Resolve confirmed findings from independent `/verify-pr` (promoting any failing repro probe from Verifier into a permanent regression test alongside the root-cause fix), re-run affected gates, push, and reply with a concise 3–5 line completion summary (status, PR link, head SHA, risks/gaps).
