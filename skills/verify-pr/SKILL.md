---
name: verify-pr
description: Independent Verifier workflow to audit a ready pull request against its confirmed GitHub issue on headRefOid, silently re-run repo static/test checks, collect independent multi-scenario runtime evidence and coverage gaps, check rebase patch identity with patch-id.sh, validate a compact verdict with check-verdict.sh, and post PASS, PASS+NOTES, or FAIL. Must not be run by the PR author. Use for /verify-pr on a ready pull request.
disable-model-invocation: true
---

# Verify PR

Independent Verifier role: audit a ready pull request cold against its confirmed issue on `headRefOid`. **You must not be the PR author or Owner.** Never edit product code, push, approve, or merge; only inspect, run verification on `headRefOid`, post a validated verdict comment, open follow-up issues, or post `[STOP-THE-LINE]` if the contract is unexecutable.

## 1. Check entry state and rebase patch-id

Fetch issue, PR, and diff (`gh issue view <issue> -R <owner/repo> --json title,state,body,comments`, `gh pr view <pr> -R <owner/repo> --json number,state,isDraft,baseRefName,headRefName,headRefOid,body,comments,reviews,statusCheckRollup`, `gh pr diff <pr> -R <owner/repo>`). Enter only when the issue is `OPEN` and `[CONFIRMED]` with no open `[STOP-THE-LINE]`, PR is `OPEN` and non-draft, and CI is green or unconfigured. Bind your verdict strictly to `headRefOid`.

Compute patch identity on a local checkout (`--help` lists flags and exit codes):

```bash
bash <this-skill>/scripts/patch-id.sh --repo <path> --base <remote>/<base> --head <head-sha> [--compare <prior-patch-id>]
```

If `--compare` against a prior `PASS` or `PASS+NOTES` `patch_id` exits `0` and CI (or fast repo checks) is green, skip full runtime re-run and post a carry-forward verdict (`rebase_of`, `Execution: rebase-carry-forward`).

## 2. Re-run static/test checks silently and collect independent runtime evidence

Read the confirmed issue and changed files in full (not only hunks), then check out `headRefOid`:
1. **Silent static/test re-run**: independently run target-repo `AGENTS.md` checks. Passing checks need no log dump; if any fails, immediately return `[VERDICT: FAIL]` to Owner.
2. **Independent runtime verification**: exercise broader or alternate scenarios using the repo's `verify-<repo>` skill (skipping mutating steps) or [runtime-surfaces.md](../create-verification-skill/references/runtime-surfaces.md) (file a non-blocking follow-up suggesting `/create-verification-skill` when repeatedly absent). Record metrics, visuals, and explicit `Not Covered (Gaps)`; never rely solely on PR-pasted logs.
3. **Architecture & shortcut audit**: check module boundaries, edge cases, cleanup, and allowlisted `repo-docs`; flag AI shortcuts or unscoped platform/environment hardcoding in generic modules.
4. **Hard bars**: blocked required runtime verification MUST be `[VERDICT: FAIL]` (`Execution: blocked (<reason>)`) or `[STOP-THE-LINE]` per [agent-handoff.md](../plan-issue/references/agent-handoff.md) if the contract is unexecutable. Provably wrong runtime behavior or unscoped hardcoding MUST be `Blocking` (`FAIL`), never downgraded to `PASS+NOTES`.

## 3. Validate, post verdict, and reply concisely

Draft from the verbatim skeleton (no `<details>` audit dump, no passing command logs), validate, and post with inline visual attachments:

```bash
bash <this-skill>/scripts/patch-id.sh --template
bash <this-skill>/scripts/check-verdict.sh <verdict-file>
gh pr comment <pr> -R <owner/repo> --body-file <verdict-file> [--attach <file>#<alt>...]
```

Drop unverified findings. File `follow-up: #<issue>` for every `Non-blocking` note under `PASS+NOTES`. After posting, reply in chat using the `<= 6` line Verdict Summary in [agent-handoff.md](../plan-issue/references/agent-handoff.md).
