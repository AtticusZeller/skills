---
name: verify-pr
description: Independent Verifier and Reviewer for a ready pull request on headRefOid. Audits architecture and layer ownership, realistic functionality, correctness, performance, contract/rule compliance, and PR accuracy without duplicating green CI, then outputs a validated verdict (or receipt under /coordinate). Run by an agent distinct from the PR author. Use for /verify-pr on a ready pull request.
disable-model-invocation: true
---

# Verify PR

Independent Verifier and Reviewer (distinct from the PR author): audit a ready PR cold on `headRefOid` strictly read-only (never commit or push to the PR branch). Under `/coordinate`, return a Verification Receipt instead of writing to GitHub.

## 1. Entry state, CI trust, and rebase carry-forward

Fetch issue, PR metadata, and diff via `gh`. Proceed when the issue is `OPEN` and `[CONFIRMED]` (no open `[STOP-THE-LINE]`), the PR is `OPEN` and non-draft, and CI is green or unconfigured. Bind the verdict to `headRefOid` and compute `patch_id`:

```bash
bash <this-skill>/scripts/patch-id.sh --repo <path> --base <remote>/<base> --head <head-sha> [--compare <prior-patch-id>]
```

Trust green CI on `headRefOid` for static checks and existing tests (run only missing required gates); when CI is unconfigured, run target-repo `AGENTS.md` static/test gates once silently (`[VERDICT: FAIL]` on failure). Carry forward a prior Verifier `PASS`/`PASS+NOTES` (`rebase_of`, `Execution: rebase-carry-forward`, skipping §2) only when `--compare` exits `0`, gates are green, and the base diff does not affect the PR's runtime behavior.

## 2. Audit cold in priority order

Read the confirmed issue and changed files in full, check out `headRefOid`, and audit in order:

1. **Architecture & layer ownership (highest)**: verify clean module boundaries, sound abstractions for long-term evolution, single-layer responsibility, policy/config externalization (no hardcoded magic numbers or tuning constants in core logic), simplicity and DRY (no over-engineering, premature abstraction, or duplicated logic), and clean removal of legacy APIs, dead code, shims, and stale references (`/principle-boundary-discipline`, `/principle-minimize-reader-load`, `/principle-subtract-before-you-add`, `/principle-migrate-callers-then-delete-legacy-apis`—each layer focuses on its own job and trusts invariants owned by lower runtimes, SDKs, or hardware).
2. **Functionality & realistic scenarios**: verify the primary, common daily workflows work end-to-end under the repository's default environment and promised contracts, backed by observable behavior tests (`/principle-test-behavior-not-implementation`).
3. **Correctness & real-artifact evidence**: follow `/principle-prove-it-works` and match the read-only verification to the change (run real software/CLI workflows, read back actual outputs, inspect diffs/artifacts via `verify-<repo>` or [runtime-surfaces.md](../create-verification-skill/references/runtime-surfaces.md)). For hardware or real-world runtime paths that cannot be reproduced offline, audit Owner's same-SHA raw artifacts and record the real-runtime check honestly under `Not Covered (Gaps)` instead of substituting contrived mocks. Audit Owner's valid same-SHA artifacts rather than repeating identical runs; `Execution: independent` records the realistic checks you actually ran, separated from audited artifacts in `- Tested:`. Clean up any temporary files afterward.
4. **Performance & efficiency**: verify the change runs efficiently on realistic workloads without clear regressions or redundant overhead.
5. **Contract, soft rules & docs**: verify confirmed issue criteria, every soft rule in the agent/repo context (`AGENTS.md`, project conventions, doc structure and allowlist discipline via `/repo-docs`, and doc/rule staleness introduced by the diff via `/neat-freak`), and that the PR Summary / review walkthrough matches the actual diff.

**Verdict bar**: issue `[VERDICT: PASS]` promptly when all five priorities hold in the repository's default environment and stated scope—evaluate along normal usage rather than manufacturing failures from unpromised env vars, non-default tool modes, or synthetic corner permutations. Reserve `[VERDICT: FAIL]` (`Blocking`) for defects that break real default usage, produce wrong results, cause clear efficiency regressions, violate architecture/layer boundaries, or contradict stated contracts; omit or mark minor items non-blocking. Attach a concrete visual path for visual/GUI/sim/rendered findings, record honest `Not Covered (Gaps)`, and escalate unexecutable contracts with `[STOP-THE-LINE]`.

## 3. Validate and publish verdict (solo mode)

Draft from the verbatim template, pass `check-verdict.sh` (enforces layout, gate consistency, `Execution`, visuals, and follow-up format), and publish:

```bash
bash <this-skill>/scripts/patch-id.sh --template
bash <this-skill>/scripts/check-verdict.sh <verdict-file>
gh pr comment <pr> -R <owner/repo> --body-file <verdict-file> [--attach <file>#<alt>...]
```

Drop unverified findings, file follow-up issues for `PASS+NOTES` non-blocking items, and reply in `<= 5` lines (verdict, PR link, runtime outcome, gaps, next action).
