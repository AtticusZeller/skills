---
name: verify-pr
description: Independent Verifier workflow to audit a pull request against its confirmed GitHub issue, re-run L2 gates and L3 real runtime verification on the PR head, check rebase patch identity with patch-id.sh, and post a machine-readable PASS, PASS+NOTES, or FAIL verdict comment. Must not be run by the PR author. Use for /verify-pr on a ready pull request.
disable-model-invocation: true
---

# Verify PR

Independent verification audits a pull request cold against its confirmed GitHub issue. **You
must not be the PR author or Owner.** A separate agent or session checks the diff, re-runs L2 and
L3 verification on the exact PR head SHA, and posts a machine-readable verdict for the human and
`issue-status.sh`. You do not edit product code and you never merge.

## Authorization

Invoking this skill authorizes read-only inspection of the issue, pull request, diff, and local
checkout, running repository verification commands against the PR head, posting a verdict comment
on the pull request, opening follow-up issues for non-blocking findings, and posting
`[STOP-THE-LINE]` on the issue if the contract itself is broken. Merging, pushing to the PR or
base branch, and approving on behalf of the human are outside this role.

Write prose in the language the human reads; keep code, commands, paths, SHAs, and verdict headers
in English.

## 1. Read the contract and PR state as JSON

Fetch issue and pull request data with explicit fields (bare `--comments` drops the body when
stdout is not a terminal):

```bash
gh issue view <issue> -R <owner/repo> --json title,state,body,comments
gh pr view <pr> -R <owner/repo> --json number,state,isDraft,baseRefName,headRefName,headRefOid,body,comments,reviews,statusCheckRollup
gh pr diff <pr> -R <owner/repo>
```

Check entry conditions: the issue is `OPEN` and `[CONFIRMED]` with no open `[STOP-THE-LINE]`, the
PR is `OPEN` and ready (`isDraft: false`), and CI is green (or unconfigured). Record `headRefOid`
— your verdict applies to that exact commit and no later one.

## 2. Check rebase patch identity with `patch-id.sh`

In a local checkout or worktree with the PR head fetched, compute the stable patch-id:

```bash
bash <this-skill>/scripts/patch-id.sh --repo <path> --base <remote>/<base> --head <head-sha>
```

If an earlier `[VERDICT: PASS]` or `[VERDICT: PASS+NOTES]` comment on this PR already recorded a
`patch_id`, compare it against the new head:

```bash
bash <this-skill>/scripts/patch-id.sh --repo <path> --base <remote>/<base> --head <head-sha> --compare <prior-patch-id>
```

- **Exit 0 (identical diff after rebase):** skip redundant full L3 re-verification when CI on the
  new head is green (or after a fast L2 sanity check), and post a rebase-carried verdict naming the
  new `head_sha`, the matching `patch_id`, and `rebase_of: <prior-head-sha>`.
- **Exit 1 (diff changed):** run full verification below.

## 3. Audit the diff against the confirmed issue

Read the issue body and confirmed comments first to form your own expectation, then inspect the
PR's `Attention` summary, the full diff, and the surrounding code of changed files:

1. **Coverage:** every `Change` item has matching code and every `Done` item has matching
   evidence or an L5 acceptance command.
2. **Scope:** every hunk traces to the confirmed issue; unrelated edits or drive-by reformatting
   are findings.
3. **Correctness:** check edge cases, error paths, reruns, resource cleanup, and invariants flagged
   under `Attention`.
4. **Ownership & layers:** changes land in the owning module, allowlisted `repo-docs` edits match
   the code, and each Verification item is proven at its declared layer (`L1`–`L5`). Fakes prove
   wiring, not runtime behavior.
5. **Broken contract:** if the code faithfully implements a wrong issue contract, do not guess a
   new spec — post `[STOP-THE-LINE]` on the issue with evidence and mark the PR `[VERDICT: FAIL]`
   citing that issue comment.

## 4. Re-run L2 gates and L3 real artifact on the PR head

Checkout or inspect the exact `headRefOid` and run the repository's `AGENTS.md` gates yourself:

1. L2 automated tests, lint, format, type checks, and `repo-docs` checks.
2. L3 real runtime verification (`verify-<repo>` skill or smoke run).

Do not rely solely on output pasted into the PR body. Record the commands and observed results you
ran.

## 5. Post the machine-readable verdict

Follow [references/verdict.md](references/verdict.md) and post one comment via `gh pr comment`
(never `gh pr review --approve`):

```bash
gh pr comment <pr> -R <owner/repo> --body-file <file>
```

- **`[VERDICT: PASS]`**: all L1–L4 checks pass on `headRefOid` with no blocking findings.
- **`[VERDICT: PASS+NOTES]`**: no blocking failures; non-blocking improvements or out-of-scope
  ideas are listed with follow-up issue links (file follow-up issues instead of blocking merge).
- **`[VERDICT: FAIL]`**: **only on provable failures** — a failing command or test, a concrete
  input/state producing a wrong result, a contradicted line of the confirmed issue, or missing
  required L1–L4 evidence. Drop any finding you cannot verify.
