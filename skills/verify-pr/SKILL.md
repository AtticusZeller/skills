---
name: verify-pr
description: Independent Verifier workflow to audit a pull request against its confirmed GitHub issue on headRefOid, silently re-run L2 gates, focus on independent multi-scenario L3 runtime evidence and coverage gaps, check rebase patch identity with patch-id.sh, validate a compact no-details L5 verdict with check-verdict.sh, and post PASS, PASS+NOTES, or FAIL. Must not be run by the PR author. Use for /verify-pr on a ready pull request.
disable-model-invocation: true
---

# Verify PR

Independent Verifier role: audit a ready pull request cold against its confirmed issue on `headRefOid`. **You must not be the PR author or Owner.** Never edit product code, push to any branch, use `gh pr review --approve`, or merge.

Authorized actions: read-only inspection of issue, PR, diff, and checkout; independent execution of L2/L3 verification on `headRefOid`; posting a validated verdict comment (`gh pr comment`); opening follow-up issues for non-blocking notes; and posting `[STOP-THE-LINE]` on the issue if the confirmed contract is broken or unexecutable.

## 1. Read issue, PR, and diff

Fetch explicit JSON fields (`--comments` alone drops the body on non-TTY):

```bash
gh issue view <issue> -R <owner/repo> --json title,state,body,comments
gh pr view <pr> -R <owner/repo> --json number,state,isDraft,baseRefName,headRefName,headRefOid,body,comments,reviews,statusCheckRollup
gh pr diff <pr> -R <owner/repo>
```

Verify entry state: issue is `OPEN` and `[CONFIRMED]` with no open `[STOP-THE-LINE]`, PR is `OPEN` and `isDraft: false`, and CI is green (or unconfigured). Record `headRefOid` — your verdict binds to that commit only.

## 2. Check rebase patch identity

Compute the stable patch-id on a local checkout (`--help` lists flags and exit codes):

```bash
bash <this-skill>/scripts/patch-id.sh --repo <path> --base <remote>/<base> --head <head-sha> [--compare <prior-patch-id>]
```

If `--compare` against a prior `PASS` or `PASS+NOTES` `patch_id` exits `0` and CI (or a fast L2 check) is green, skip full L3 re-run and post a carry-forward verdict (`rebase_of`, `Execution: rebase-carry-forward`). Otherwise run full verification below.

## 3. Silent L2, independent L3, and architecture audit

Read the confirmed issue and changed files in full (not only hunks), then check out `headRefOid`:
1. **Silent L2 re-run**: independently run target-repo `AGENTS.md` L2 gates (never edit code). Passing L2 needs no log dump; if any gate fails, immediately return `[VERDICT: FAIL]` to Owner.
2. **Independent multi-scenario L3**: focus effort on runtime evidence from broader or alternate scenarios using the repo's `verify-<repo>` skill (skipping mutating steps) or [runtime-surfaces.md](../create-verification-skill/references/runtime-surfaces.md) (suggest `/create-verification-skill` as a non-blocking follow-up if repeatedly absent). Record metrics, visuals, and explicit `Not Covered (Gaps)`; never rely solely on PR-pasted logs.
3. **Architecture & shortcut audit**: check module boundaries, edge cases, cleanup, and allowlisted `repo-docs`; flag AI shortcuts or unscoped platform/environment hardcoding in generic modules.
4. **Hard L3 & no defect downgrading**: if required L3 cannot run, never issue `PASS` or `PASS+NOTES` — post `[VERDICT: FAIL]` with `Execution: blocked (<reason>)` (or `[STOP-THE-LINE]` per [agent-handoff.md](../plan-issue/references/agent-handoff.md) if the contract itself is unexecutable). Any provably wrong L3 behavior or unscoped hardcoding MUST be `Blocking` (`FAIL`), never downgraded to `PASS+NOTES`.

## 4. Validate, post compact L5 verdict, and reply concisely

Draft from the verbatim skeleton (no `<details>` audit dump, no passing command logs), validate with `check-verdict.sh`, and post with inline visual attachments:

```bash
bash <this-skill>/scripts/patch-id.sh --template
bash <this-skill>/scripts/check-verdict.sh <verdict-file>
gh pr comment <pr> -R <owner/repo> --body-file <verdict-file> [--attach <file>#<alt>...]
```

- **`[VERDICT: PASS]`**: L1–L4 pass on `headRefOid` with independent (or valid carry-forward / `not-applicable`) L3 and `None.` findings.
- **`[VERDICT: PASS+NOTES]`**: zero `Blocking` findings; file `follow-up: #<issue>` for each `Non-blocking` note.
- **`[VERDICT: FAIL]`**: one or more `Blocking` findings (failing L2/L3, provable L3 defect, unscoped hardcoding, contract violation, or blocked L3). Drop unverified findings.
- **Chat reply**: after posting the comment, reply using the <= 6 line Verdict Summary template in [agent-handoff.md](../plan-issue/references/agent-handoff.md).
