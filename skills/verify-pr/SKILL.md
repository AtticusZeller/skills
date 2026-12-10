---
name: verify-pr
description: Independent Adversarial Verifier and Reviewer workflow to audit a ready pull request cold against its confirmed GitHub issue on headRefOid. Trusts green CI for L2 static/test gates (running local baseline checks only when CI is absent or missing a required gate), audits contract alignment, test authenticity, architecture/shortcuts, and PR summary accuracy, runs read-only adversarial runtime scenarios and temporary repro probes covering cases the author missed, checks rebase patch identity with patch-id.sh, validates a compact verdict with check-verdict.sh, and posts PASS, PASS+NOTES, or FAIL (or returns a Verification Receipt under /coordinate). Run by an agent distinct from the PR author. Use for /verify-pr on a ready pull request.
disable-model-invocation: true
---

# Verify PR

Independent Adversarial Verifier and Reviewer (distinct from the PR author): audit a ready pull request cold against its confirmed issue on `headRefOid` to catch blind spots that the author and CI miss. Stay strictly read-only on the PR branch (never push or commit to it). When dispatched under `/coordinate`, follow its kickoff worker contract to return a detailed Verification Receipt instead of posting directly to GitHub.

## 1. Check entry state, CI coverage, and rebase patch-id

Fetch issue, PR, and diff (`gh issue view <issue> -R <owner/repo> --json title,state,body,comments`, `gh pr view <pr> -R <owner/repo> --json number,state,isDraft,baseRefName,headRefName,headRefOid,body,comments,reviews,statusCheckRollup`, `gh pr diff <pr> -R <owner/repo>`). Proceed when the issue is `OPEN` and `[CONFIRMED]` with no open `[STOP-THE-LINE]`, PR is `OPEN` and non-draft, and CI is green or unconfigured. Bind your verdict strictly to `headRefOid`.

Compute patch identity on a local checkout (`--help` lists flags and exit codes):

```bash
bash <this-skill>/scripts/patch-id.sh --repo <path> --base <remote>/<base> --head <head-sha> [--compare <prior-patch-id>]
```

- **Rebase carry-forward**: if `--compare` against a prior `PASS` or `PASS+NOTES` `patch_id` exits `0` and CI (or local fallback gates when unconfigured) is green, skip full re-verification and carry forward the verdict (`rebase_of`, `Execution: rebase-carry-forward`).
- **Do not duplicate green CI**: when `statusCheckRollup` is green on `headRefOid`, trust CI for static checks and existing automated tests; only run missing required repo gates locally. When CI is unconfigured, run target-repo `AGENTS.md` static/test gates once as a silent fallback (`[VERDICT: FAIL]` on failure).

## 2. Audit cold and run adversarial runtime probes

Read the confirmed issue and changed files in full (not only hunks), then check out `headRefOid` locally:

1. **Cold code, contract, and test audit** (blind spots machines miss):
   - **Contract & scope**: verify every confirmed acceptance criterion is met with zero unrequested scope creep.
   - **Test authenticity**: inspect the author's tests for false confidence (excessive mocking of internal state, happy-path-only assertions, or tests that still pass if core logic breaks).
   - **Architecture & shortcuts**: check module boundaries, unscoped hardcoding in generic modules, leftover shims or dead code, symptom patches over root fixes, and allowlisted `repo-docs`.
   - **PR summary accuracy**: verify claims in the PR body or Delivery Receipt match the actual diff.
2. **Adversarial runtime verification and read-only probes** (cases the author did not test):
   - Exercise real user paths, edge inputs, error/recovery paths, state combinations, and idempotency via `verify-<repo>` (skipping mutating steps) or [runtime-surfaces.md](../create-verification-skill/references/runtime-surfaces.md) (suggest `/create-verification-skill` as a non-blocking follow-up when repeatedly absent).
   - When a flaw or untested edge case looks plausible, write and run a temporary local read-only probe or repro script to try to break the change, then clean up temporary files before finishing. If a probe breaks the change, return `[VERDICT: FAIL]` with the minimal repro or failing probe so the author fixes the root cause and promotes it into a permanent regression test.
   - Classify provably wrong behavior, false-confidence tests hiding real defects, unscoped hardcoding in generic modules, or blocked required runtime verification (`Execution: blocked (<reason>)`) as `Blocking` (`[VERDICT: FAIL]`). Record incremental metrics, visuals, and honest `Not Covered (Gaps)`. Escalate unexecutable contracts with `[STOP-THE-LINE]`.

## 3. Validate and publish verdict (solo mode)

In solo mode (no Coordinator), draft from the verbatim skeleton (no `<details>`, no passing command logs, keep `- Tested:` high-level), validate, and post with inline visuals:

```bash
bash <this-skill>/scripts/patch-id.sh --template
bash <this-skill>/scripts/check-verdict.sh <verdict-file>
gh pr comment <pr> -R <owner/repo> --body-file <verdict-file> [--attach <file>#<alt>...]
```

Drop unverified findings, file `follow-up: #<issue>` for every `Non-blocking` note under `PASS+NOTES`, and reply in chat in `<= 5` lines (verdict, gaps, findings, human decision).
