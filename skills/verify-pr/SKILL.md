---
name: verify-pr
description: Independent Verifier workflow to audit a pull request against its confirmed GitHub issue, independently re-run L2 gates and domain-appropriate L3 runtime verification on the PR head, check rebase patch identity with patch-id.sh, validate dual-audience verdicts with check-verdict.sh, and post a machine-readable PASS, PASS+NOTES, or FAIL comment with optional visual attachments. Must not be run by the PR author. Use for /verify-pr on a ready pull request.
disable-model-invocation: true
---

# Verify PR

Independent Verifier role: audit a ready pull request cold against its confirmed GitHub issue on the exact PR head SHA. **You must not be the PR author or Owner.** Never edit product code, push to any branch, use `gh pr review --approve`, or merge.

Authorized actions: read-only inspection of issue, PR, diff, and local checkout; independent execution of verification commands on `headRefOid`; posting a validated verdict comment (`gh pr comment`); opening follow-up issues for non-blocking notes; and posting `[STOP-THE-LINE]` on the issue if the confirmed contract is broken or unexecutable.

## 1. Read issue, PR, and diff as JSON

Fetch explicit fields (bare `--comments` drops the body on non-TTY):

```bash
gh issue view <issue> -R <owner/repo> --json title,state,body,comments
gh pr view <pr> -R <owner/repo> --json number,state,isDraft,baseRefName,headRefName,headRefOid,body,comments,reviews,statusCheckRollup
gh pr diff <pr> -R <owner/repo>
```

Verify entry state: issue is `OPEN` and `[CONFIRMED]` with no open `[STOP-THE-LINE]`, PR is `OPEN` and `isDraft: false`, and CI is green (or unconfigured). Record `headRefOid` — your verdict binds to that commit only.

## 2. Check rebase patch identity

Compute the stable patch-id on a local checkout with `<remote>/<base>` and `headRefOid` fetched (`--help` lists flags and exit codes):

```bash
bash <this-skill>/scripts/patch-id.sh --repo <path> --base <remote>/<base> --head <head-sha> [--compare <prior-patch-id>]
```

If `--compare` against a prior `PASS` or `PASS+NOTES` `patch_id` exits `0` and CI on the new head is green (or passes a fast L2 check), skip full L3 re-verification and post a carry-forward verdict with `rebase_of: <prior-head-sha>` and `Execution: rebase-carry-forward`. If exit `1`, run full verification below.

## 3. Audit diff and independently run L2 + L3 on `headRefOid`

Read the confirmed issue first, then changed files in full (not only hunks) and any PR `Attention` section:
1. **Coverage & correctness:** every `Change` and `Done` item maps to code and layer-matched evidence (`L1`–`L5`); verify edge cases, error paths, cleanup, ownership, and allowlisted `repo-docs`. Fakes prove wiring, not runtime behavior.
2. **Independent L2 + L3:** check out `headRefOid` and run target-repo `AGENTS.md` L2 gates plus L3 checks using any target-repo `verify-<repo>` skill first (skipping mutating dev-loop steps), or domain recipes from [runtime-surfaces.md](../create-verification-skill/references/runtime-surfaces.md) when no `verify-<repo>` exists (suggest `/create-verification-skill` as a non-blocking follow-up if the repo repeatedly lacks scripted L3). Never rely solely on logs pasted in the PR.
3. **Hard L3 & contract stop:** if required L3 cannot run independently (blocked by hardware, environment, credentials, or missing weights), **never** issue `PASS` or `PASS+NOTES` — post `[VERDICT: FAIL]` with `Execution: blocked (<reason>)`, or post `[STOP-THE-LINE]` on the issue when the confirmed contract itself is broken or unexecutable.
4. **No defect downgrading:** any provably wrong behavior observed in L3 metrics or visuals (violating `Done` or representative-scene correctness), and any unscoped platform/environment hardcoding shortcut in a generic module, MUST be classified as `Blocking` and issued `[VERDICT: FAIL]` — never downgraded to `PASS+NOTES`.

## 4. Validate and post dual-audience verdict

Draft from the verbatim skeleton, keep the top fold concise for humans (one-sentence L1–L5 summary, structured `Runtime L3 Evidence`, findings, L5 items) with raw commands, exit codes, and traces inside `<details>`, run `check-verdict.sh` before posting, and attach visually observable L3 artifacts inline:

```bash
bash <this-skill>/scripts/patch-id.sh --template
bash <this-skill>/scripts/check-verdict.sh <verdict-file>
gh pr comment <pr> -R <owner/repo> --body-file <verdict-file> [--attach <file>#<alt>...]
```

- **`[VERDICT: PASS]`**: all L1–L4 checks pass on `headRefOid` with independent (or valid carry-forward / `not-applicable`) L3 and zero `Blocking` or `Non-blocking` findings (`None.`).
- **`[VERDICT: PASS+NOTES]`**: same pass bar as `PASS` with zero `Blocking` findings; file `follow-up:` issues for `Non-blocking` ideas instead of blocking merge (never for provable L3 defects or unscoped hardcoding).
- **`[VERDICT: FAIL]`**: one or more `Blocking` findings — failing command/test, provably wrong behavior in L3 metrics/visuals, unscoped platform/environment hardcoding in a generic module, violated issue contract, or blocked/missing required L1–L4 evidence. Drop unverified findings.
