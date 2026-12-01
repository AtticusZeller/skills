---
name: ship-issue
description: Owner workflow to implement a confirmed GitHub issue in a dedicated worktree and drive one pull request to verification-ready state. Creates branch issue-N and worktree via start-task.sh without editing the issue, runs repo L2/L3 gates, syncs allowlisted repo-docs before marking ready, tracks local decisions.tsv for cross-model Attention review, babysits CI, and answers Verifier findings. Use for /ship-issue on a confirmed issue.
disable-model-invocation: true
---

# Ship Issue

**1 issue = 1 owner = 1 pull request.** As Owner you take a confirmed GitHub issue from a clean
worktree through implementation, repository gates, allowlisted documentation sync, CI, and
Verifier feedback until the pull request is ready for human merge. You **never self-verify** (do
not post `[VERDICT: ...]`) and **never self-merge**.

## Authorization

Invoking this skill authorizes creating or reusing branch `issue-<N>` and its worktree, pushing
`issue-<N>` to the matched remote, opening/editing/marking-ready the pull request, and commenting
on the issue and pull request. Merging, pushing to the base branch, editing the issue body,
closing issues, and deleting remote branches require an explicit human instruction.

Write pull request bodies and comments in the language the human reads; keep code, identifiers,
commands, observed output, and markers intact.

## 1. Check the entry gate

Read the issue as JSON before creating any branch or editing any file:

```bash
gh issue view <issue> -R <owner/repo> --json title,state,body,comments
```

Enter only when the issue is `OPEN`, has a `[CONFIRMED]` comment, and has no open
`[STOP-THE-LINE]` comment. If confirmation is missing or a stop-the-line is open, stop and hand
back to `plan-issue` or the human.

## 2. Create or reuse the worktree

Run `scripts/start-task.sh` from a checkout of the issue's repository:

```bash
bash <this-skill>/scripts/start-task.sh <issue> [--repo owner/repo] [--dir path] [--base branch]
```

The script matches the remote whose URL belongs to `<owner/repo>`, fetches it, refuses to overwrite
a local branch that is behind or diverged from the pushed one, creates or reuses fixed branch
`issue-<N>` and worktree `~/worktrees/<repo>/issue-<N>`, prints resolved `repo`, `remote`, `base`,
`merge_base`, `branch`, and `worktree`, and **never edits the GitHub issue body**. Work only inside
that worktree.

## 3. Open a draft pull request early

After your first commit and push to the matched remote (`git push -u <remote> issue-<N>`), open a
draft pull request following [references/pr.md](references/pr.md). Start the body with
`Closes #<issue>`.

## 4. Implement and track local decisions

- Implement every `Change` item strictly inside the confirmed issue scope.
- Maintain a local, uncommitted `decisions.tsv` at `$(git rev-parse --git-dir)/decisions.tsv`
  (columns: `topic`, `choice`, `alternatives`, `reason`, `files`) recording non-obvious trade-offs
  and invariants as you work. Do not commit `decisions.tsv`.
- **Stop the line when the issue is wrong.** If an assumption fails, a contract is undefined, or
  the base moved in a way that invalidates the plan, stop work on affected items and post an issue
  comment whose first line is `[STOP-THE-LINE]` with the observed evidence, options, and blocked
  items. Do not silently patch around an unconfirmed plan change; wait for Coordinator and the
  human to revise the issue and post a new `[CONFIRMED]`.

## 5. Run repository gates in order

Follow the target repository's `AGENTS.md` gate table and stop at the first failure:

1. L2 automated tests (for Python: `uv run pytest`).
2. L2 lint, format, and type checks scoped to changed files (avoid unrelated reformatting).
3. L3 runtime verification: the repository's `verify-<repo>` skill or smoke run.

Fix root causes (`principle-fix-root-causes`); never weaken tests or silence checks to pass.

## 6. Sync allowlisted docs as the final commit before code-ready

If the change updates knowledge permitted by `repo-docs` (for example `docs/<topic>-spec.md` or
`docs/experiments.md`), update those allowlisted docs and run the `repo-docs` check in the **final
commit before marking the pull request ready**. There is **no post-acceptance closeout SHA**: code
and allowlisted docs land on the same verified head SHA.

## 7. Distil Attention summary and update the PR body

Before marking the pull request ready:

- Following `show-me-your-work`, distil `decisions.tsv` and the diff into a concise `Attention`
  section highlighting riskiest hunks, invariants, and trade-offs, and run a cross-model review of
  that summary (record `reviewed by <model>` in the PR body).
- Paste head-SHA verification commands and observed output mapped to every L1–L5 issue item in
  [references/pr.md](references/pr.md). State explicitly what fakes or skipped paths do not prove.
  List L5 commands and pass criteria for the human without claiming they passed.
- Tick issue or checklist boxes only against verified evidence on the current head SHA.

## 8. Mark ready, babysit CI, and answer Verifier findings

1. Push the final head SHA and mark the pull request ready (`gh pr ready <pr> -R <owner/repo>`).
2. Rebase onto `<remote>/<base>` when required and babysit CI until checks are green.
3. Hand off to an independent `verify-pr` agent.
4. Answer every Verifier finding on the pull request: verify each finding yourself, push a fixing
   commit with refreshed head-SHA gate evidence for confirmed bugs, or post verified
   counter-evidence. Wait for the independent Verifier's `PASS` or `PASS+NOTES` and the human's L5
   acceptance and merge.
