---
name: verify-pr
description: Independent Verifier workflow to audit a ready pull request against its confirmed GitHub issue on headRefOid, silently re-run repo static/test checks, collect independent multi-scenario runtime evidence and coverage gaps, check rebase patch identity with patch-id.sh, validate a compact verdict with check-verdict.sh, and post PASS, PASS+NOTES, or FAIL (or return a Verification Receipt when dispatched under /coordinate). Run by an agent distinct from the PR author. Use for /verify-pr on a ready pull request.
disable-model-invocation: true
---

# Verify PR

Independent Verifier role (distinct from the PR author): audit a ready pull request cold against its confirmed issue on `headRefOid` using read-only code inspection and local verification execution. When dispatched under `/coordinate`, follow its kickoff worker contract to return a detailed Verification Receipt instead of posting directly to GitHub.

## 1. Check entry state and rebase patch-id

Fetch issue, PR, and diff (`gh issue view <issue> -R <owner/repo> --json title,state,body,comments`, `gh pr view <pr> -R <owner/repo> --json number,state,isDraft,baseRefName,headRefName,headRefOid,body,comments,reviews,statusCheckRollup`, `gh pr diff <pr> -R <owner/repo>`). Proceed when the issue is `OPEN` and `[CONFIRMED]` with no open `[STOP-THE-LINE]`, PR is `OPEN` and non-draft, and CI is green or unconfigured. Bind your verdict strictly to `headRefOid`.

Compute patch identity on a local checkout (`--help` lists flags and exit codes):

```bash
bash <this-skill>/scripts/patch-id.sh --repo <path> --base <remote>/<base> --head <head-sha> [--compare <prior-patch-id>]
```

If `--compare` against a prior `PASS` or `PASS+NOTES` `patch_id` exits `0` and CI (or fast repo checks) is green, skip full runtime re-run and carry forward the verdict (`rebase_of`, `Execution: rebase-carry-forward`).

## 2. Re-run static/test checks silently and collect independent runtime evidence

Read the confirmed issue and changed files in full (not only hunks), then check out `headRefOid`:
1. **Silent static/test re-run**: independently run target-repo `AGENTS.md` checks. Passing checks stay silent; if any fails, immediately return `[VERDICT: FAIL]`.
2. **Independent runtime verification**: exercise broader or alternate scenarios using the repo's `verify-<repo>` skill (skipping mutating steps) or [runtime-surfaces.md](../create-verification-skill/references/runtime-surfaces.md) (suggest `/create-verification-skill` as a non-blocking follow-up when repeatedly absent). Record metrics, visuals, and explicit `Not Covered (Gaps)`.
3. **Architecture & shortcut audit**: check module boundaries, edge cases, cleanup, `PR Summary` accuracy, and allowlisted `repo-docs`; classify provably wrong runtime behavior, unscoped hardcoding in generic modules, or blocked required runtime verification (`Execution: blocked (<reason>)`) as `Blocking` (`[VERDICT: FAIL]`). Escalate unexecutable contracts with `[STOP-THE-LINE]`.

## 3. Validate and publish verdict (solo mode)

In solo mode (no Coordinator), draft from the verbatim skeleton (no `<details>`, no passing command logs, keep `- Tested:` high-level), validate, and post with inline visuals:

```bash
bash <this-skill>/scripts/patch-id.sh --template
bash <this-skill>/scripts/check-verdict.sh <verdict-file>
gh pr comment <pr> -R <owner/repo> --body-file <verdict-file> [--attach <file>#<alt>...]
```

Drop unverified findings, file `follow-up: #<issue>` for every `Non-blocking` note under `PASS+NOTES`, and reply in chat in `<= 5` lines (verdict, gaps, findings, human decision).
