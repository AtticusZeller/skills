---
name: verify-pr
description: Independent Verifier workflow to audit a pull request against its confirmed GitHub issue, re-run L2 gates and L3 runtime verification on the PR head, check rebase patch identity with patch-id.sh, and post a machine-readable PASS, PASS+NOTES, or FAIL verdict comment. Must not be run by the PR author. Use for /verify-pr on a ready pull request.
disable-model-invocation: true
---

# Verify PR

Independent Verifier role: audit a ready pull request cold against its confirmed GitHub issue on the exact PR head SHA. **You must not be the PR author or Owner.** Never edit product code, push to any branch, use `gh pr review --approve`, or merge.

Authorized actions: read-only inspection of issue, PR, diff, and local checkout; running verification commands on the PR head; posting a verdict comment (`gh pr comment`); opening follow-up issues for non-blocking notes; and posting `[STOP-THE-LINE]` on the issue if the contract itself is broken.

## 1. Read issue, PR, and diff as JSON

Fetch explicit fields (bare `--comments` drops the body on non-TTY):

```bash
gh issue view <issue> -R <owner/repo> --json title,state,body,comments
gh pr view <pr> -R <owner/repo> --json number,state,isDraft,baseRefName,headRefName,headRefOid,body,comments,reviews,statusCheckRollup
gh pr diff <pr> -R <owner/repo>
```

Verify entry state: issue is `OPEN` and `[CONFIRMED]` with no open `[STOP-THE-LINE]`, PR is `OPEN` and `isDraft: false`, and CI is green (or unconfigured). Record `headRefOid` — your verdict binds to that commit only.

## 2. Check rebase patch identity

Compute the stable patch-id on a local checkout with the PR head fetched (`--help` lists flags and exit codes):

```bash
bash <this-skill>/scripts/patch-id.sh --repo <path> --base <remote>/<base> --head <head-sha> [--compare <prior-patch-id>]
```

If comparing against a prior `PASS` or `PASS+NOTES` `patch_id` exits `0` and CI on the new head is green (or passes a fast L2 check), skip full L3 re-verification and post a rebase carry-forward verdict with the new `head_sha`, matching `patch_id`, and `rebase_of: <prior-head-sha>`. If exit `1`, run full verification below.

## 3. Audit diff and re-run gates on `headRefOid`

Read the confirmed issue first, then changed files in full (not only hunks) and any optional PR `Attention` summary:
1. **Coverage & scope:** every `Change` and `Done` item maps to code and layer-matched evidence (`L1`–`L5`); flag unrelated edits or drive-by reformatting.
2. **Correctness & ownership:** verify edge cases, error paths, reruns, cleanup, module ownership, and optional allowlisted `repo-docs` consistency when present. Fakes prove wiring, not runtime behavior.
3. **Broken contract:** if code matches a wrong issue contract, post `[STOP-THE-LINE]` on the issue with evidence and post `[VERDICT: FAIL]` on the PR citing that comment.
4. **Independent execution:** check out `headRefOid` and re-run target-repo `AGENTS.md` L2 gates (tests, lint, format, types, and `repo-docs` check if enabled) plus L3 runtime verification (repo smoke command or `verify-<repo>` if present). Never rely solely on output pasted in the PR.

## 4. Post machine-readable verdict

Fetch the verbatim verdict skeleton and post via `gh pr comment <pr> -R <owner/repo> --body-file <file>`:

```bash
bash <this-skill>/scripts/patch-id.sh --template
```

- **`[VERDICT: PASS]`**: all L1–L4 checks pass on `headRefOid` with no blocking findings.
- **`[VERDICT: PASS+NOTES]`**: no blocking failures; file follow-up issues for non-blocking ideas instead of blocking merge.
- **`[VERDICT: FAIL]`**: **only on provable failures** — a failing command/test, concrete input/state producing a wrong result, a violated confirmed issue line, or missing required L1–L4 evidence. Drop unverified findings.
