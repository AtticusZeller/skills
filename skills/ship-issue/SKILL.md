---
name: ship-issue
description: Owner workflow to implement a confirmed GitHub issue in a dedicated worktree and drive one pull request to verification-ready state. Creates branch issue-N and worktree via start-task.sh without editing the issue, runs repo L2/L3 gates, opens and updates the PR with head-SHA evidence, babysits CI, and answers Verifier findings. Use for /ship-issue on a confirmed issue.
disable-model-invocation: true
---

# Ship Issue

**1 issue = 1 owner = 1 pull request.** Owner role: take a confirmed issue from a dedicated worktree through implementation, gates, CI, and Verifier feedback until ready for human merge. **Never self-verify** (never post `[VERDICT: ...]`), **never self-merge**, and **never edit the issue body**.

Authorized actions: create/reuse branch `issue-<N>` and its worktree, push `issue-<N>` to the matched remote, create/edit/mark-ready the PR, and comment on the issue and PR. Merging, pushing to the base branch, editing the issue body, closing issues, and deleting remote branches require explicit human instruction.

## 1. Check entry gate and create worktree

Read the issue as JSON (`--comments` alone drops the body on non-TTY):

```bash
gh issue view <issue> -R <owner/repo> --json title,state,body,comments
```

Enter only when the issue is `OPEN`, has `[CONFIRMED]`, and has no open `[STOP-THE-LINE]`; otherwise stop and hand back to `plan-issue` or the human.

From a checkout of that repo, create or reuse the worktree (`--help` lists flags and output fields):

```bash
bash <this-skill>/scripts/start-task.sh <issue> [--repo owner/repo] [--dir path] [--base branch]
```

Work strictly inside the printed `worktree`. After the first commit and push (`git push -u <remote> issue-<N>`), open a draft PR (`gh pr create --draft -R <owner/repo> --base <base> --head issue-<N> --title "<title>" --body-file <file>`) using the verbatim PR template:

```bash
bash <this-skill>/scripts/start-task.sh --template
```

## 2. Implement and stop the line when needed

- Implement every `Change` item strictly inside confirmed scope; fix root causes and never weaken tests or silence checks.
- **Stop the line** if an assumption fails, a contract is undefined, or base changes invalidate the plan: halt affected items and post an issue comment starting with `[STOP-THE-LINE]` (observed evidence, options, blocked items). Wait for Coordinator and human to revise and re-post `[CONFIRMED]`.

## 3. Run gates and optional repo hooks

Run target-repo `AGENTS.md` gates (or the confirmed issue's explicit verification scope when narrowed) in order and stop at the first failure:
1. L2 automated tests, then lint/format/type checks scoped to changed files.
2. L3 runtime verification: the repo's smoke command (or its `verify-<repo>` skill if present).

Optional hooks (only when enabled in the target repo or environment — never block the core loop if absent):
- **`repo-docs`**: sync allowlisted docs and run its check in the **final commit before marking ready** (no post-acceptance closeout SHA; code and docs share one verified head SHA).
- **`show-me-your-work`**: keep uncommitted `$(git rev-parse --absolute-git-dir)/decisions.tsv` locally; distil `## Decisions` and cross-model `## Attention` (`reviewed by <model>`) into the PR body.

## 4. Update PR evidence, babysit CI, and answer Verifier

1. Update the PR body (`gh pr edit <pr> -R <owner/repo> --body-file <file>`) with `Head SHA:`, commands and observed behavior mapped to L1–L4, explicit "Not proven" limits, and L5 acceptance commands (never mark L5 done yourself). Refresh evidence after every push.
2. Push the final head SHA, mark ready (`gh pr ready <pr> -R <owner/repo>`), rebase onto `<remote>/<base>` if required, and babysit CI until green.
3. Hand off to an independent `verify-pr` agent. Verify every finding yourself: push a fix with refreshed head-SHA evidence for confirmed bugs, or post verified counter-evidence. Wait for Verifier `PASS` / `PASS+NOTES` and human L5 merge.
