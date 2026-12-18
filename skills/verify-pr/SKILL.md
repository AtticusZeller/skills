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

1. **Architecture & layer ownership (highest)**: verify clean module boundaries, sound abstractions for the repo's long-term evolution, and single-layer responsibility (aligned with `/principle-boundary-discipline` and `/principle-subtract-before-you-add`—no symptom patches, leftover shims, or re-implementing checks owned by lower runtimes/SDKs/hardware).
2. **Functionality & realistic scenarios**: verify the primary, high-probability daily use cases work end-to-end and cover the requested requirements, backed by observable behavior tests (`/principle-test-behavior-not-implementation`).
3. **Correctness & evidence**: verify core logic, outputs, and real runtime evidence are accurate. Focus independent read-only checks on uncovered realistic paths and held-out tasks via `verify-<repo>` (skipping mutating steps) or [runtime-surfaces.md](../create-verification-skill/references/runtime-surfaces.md) (suggest `/create-verification-skill` when repeatedly absent). Audit Owner's same-SHA raw artifacts instead of repeating identical runs (re-run only when evidence is missing, stale, or suspect); `Execution: independent` still requires checks you actually ran, separated from audited artifacts in `- Tested:`. Delete temporary local probes after capturing a minimal repro.
4. **Performance & efficiency**: verify the implementation runs efficiently on realistic workloads without clear regressions or redundant overhead.
5. **Contract, docs & freshness**: verify confirmed issue criteria with no unrequested scope creep, `AGENTS.md`, doc structure and allowlist discipline (`/repo-docs`), staleness or doc/rule drift introduced by the diff (`/neat-freak`), and that PR Summary / Delivery Receipt claims match the diff.

Focus `Blocking` (`[VERDICT: FAIL]`) on high-value defects across these priorities—broken architecture or layer boundaries, failing realistic flows, wrong results, clear efficiency regressions, or real safety/privilege breaks—and keep low-probability or out-of-layer notes non-blocking or omitted. Attach a concrete visual path for every visual/GUI/sim/rendered runtime finding, record honest `Not Covered (Gaps)`, and escalate unexecutable contracts with `[STOP-THE-LINE]`.

## 3. Validate and publish verdict (solo mode)

Draft from the verbatim template, pass `check-verdict.sh` (enforces layout, gate consistency, `Execution`, visuals, and follow-up format), and publish:

```bash
bash <this-skill>/scripts/patch-id.sh --template
bash <this-skill>/scripts/check-verdict.sh <verdict-file>
gh pr comment <pr> -R <owner/repo> --body-file <verdict-file> [--attach <file>#<alt>...]
```

Drop unverified findings, file follow-up issues for `PASS+NOTES` non-blocking items, and reply in `<= 5` lines (verdict, PR link, runtime outcome, gaps, next action).
