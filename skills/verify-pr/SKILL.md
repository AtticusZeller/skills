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

1. **Architecture & layer ownership (highest)**: audit module boundaries, layer responsibility, file responsibility (prompts/docs/configs stay within their reader's role and cite rather than duplicate facts owned elsewhere), leaked tunable policy/config, unnecessary abstraction or duplicated sources of truth, and leftover callers, shims, or stale references (`/principle-boundary-discipline`, `/principle-minimize-reader-load`, `/principle-subtract-before-you-add`, `/principle-migrate-callers-then-delete-legacy-apis`).
2. **Functionality & realistic scenarios**: verify primary daily workflows work end-to-end under the repo's default environment and promised contracts, backed by observable behavior tests (`/principle-test-behavior-not-implementation`).
3. **Correctness & real-artifact evidence**: apply `/principle-prove-it-works`—match read-only checks to the change (run real software/CLI flows, inspect actual outputs/diffs via `verify-<repo>` or [runtime-surfaces.md](../create-verification-skill/references/runtime-surfaces.md)). Check logic correctness and the correctness of computations and data transformations against stated contracts using realistic scenarios and inputs. Check whether swallowed errors or hidden fallbacks mask failures. Treat numerical differences as defects only when they violate a stated contract or demonstrably affect behavior. For hardware or real-world runtime paths that cannot be reproduced offline, audit Owner's same-SHA raw artifacts and record real-runtime gaps honestly under `Not Covered (Gaps)` rather than substituting contrived mocks. Audit valid same-SHA artifacts instead of repeating identical runs; `Execution: independent` separates checks you ran from audited artifacts in `- Tested:`. Clean up temp files afterward.
4. **Performance & efficiency**: check for clear regressions or redundant overhead on realistic workloads.
5. **Contract, soft rules & docs**: audit confirmed issue criteria, repo/context soft rules (`AGENTS.md`, `/repo-docs`, `/neat-freak` for diff-induced staleness), and whether the PR Summary walkthrough matches the diff.

**Verdict bar**: the order above allocates attention, not severity. Issue `[VERDICT: PASS]` promptly when all five checks hold in the repo's default environment and stated scope. For workflows and integration paths, focus on normal usage rather than unpromised environment variables, non-default modes, or synthetic configuration permutations. Reserve `[VERDICT: FAIL]` (`Blocking`) for substantiated contract violations, broken architecture/layer boundaries, wrong behavior or real safety defects (including rare high-impact bugs), or proven efficiency regressions—never for stylistic preference; keep minor items non-blocking or omitted. Attach a concrete visual path for visual/GUI/sim/rendered findings, record honest `Not Covered (Gaps)`, and escalate unexecutable contracts with `[STOP-THE-LINE]`.

**Before FAIL on audit findings**: try to disprove each candidate `Blocking` finding in full repo context, using a fresh read-only subagent when available and permitted, otherwise rechecking it yourself. Silently discard findings that are correct in context, outside the applicable scope, already ruled out by green CI, unsupported by evidence, or pre-existing and unaffected by the PR unless explicitly in scope. Omit unverified findings at every severity.

## 3. Validate and publish verdict (solo mode)

Draft from the verbatim template, pass `check-verdict.sh` (enforces layout, gate consistency, `Execution`, visuals, and follow-up format), and publish:

```bash
bash <this-skill>/scripts/patch-id.sh --template
bash <this-skill>/scripts/check-verdict.sh <verdict-file>
gh pr comment <pr> -R <owner/repo> --body-file <verdict-file> [--attach <file>#<alt>...]
```

File follow-up issues for `PASS+NOTES` non-blocking items, and reply in `<= 5` lines (verdict, PR link, runtime outcome, gaps, next action).
