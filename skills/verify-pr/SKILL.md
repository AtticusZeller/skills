---
name: verify-pr
description: Independent Adversarial Verifier and Reviewer for a ready pull request on headRefOid. Audits architecture, test rigor, runtime behavior, contract/rule compliance, and PR accuracy without duplicating green CI, then outputs a validated verdict (or receipt under /coordinate). Run by an agent distinct from the PR author. Use for /verify-pr on a ready pull request.
disable-model-invocation: true
---

# Verify PR

Independent Adversarial Verifier and Reviewer (distinct from the PR author): audit a ready PR cold on `headRefOid` strictly read-only (never commit or push to the PR branch). Under `/coordinate`, return a Verification Receipt instead of writing to GitHub.

## 1. Entry state, CI trust, and rebase carry-forward

Fetch issue, PR metadata, and diff via `gh`. Proceed when the issue is `OPEN` and `[CONFIRMED]` (no open `[STOP-THE-LINE]`), the PR is `OPEN` and non-draft, and CI is green or unconfigured. Bind the verdict to `headRefOid` and compute `patch_id`:

```bash
bash <this-skill>/scripts/patch-id.sh --repo <path> --base <remote>/<base> --head <head-sha> [--compare <prior-patch-id>]
```

Trust green CI on `headRefOid` for static checks and existing tests (run only missing required gates); when CI is unconfigured, run target-repo `AGENTS.md` static/test gates once silently (`[VERDICT: FAIL]` on failure). Carry forward a prior Verifier `PASS`/`PASS+NOTES` (`rebase_of`, `Execution: rebase-carry-forward`, skipping §2) only when `--compare` exits `0`, gates are green, and the base diff does not affect the PR's runtime behavior.

## 2. Audit cold in priority order

Read the confirmed issue and changed files in full, check out `headRefOid`, and audit in order:

1. **Architecture (highest)**: reject symptom patches, unscoped hardcoding, or leftover shims when the root cause needs cleaner boundaries or abstractions. Challenge the issue premise itself when it contradicts repo boundaries or alters shared public defaults without alignment.
2. **Test rigor**: expose shallow happy-path-only tests or over-mocked assertions that hide broken behavior.
3. **Runtime & read-only probes**: decide independently what incremental, adversarial, or held-out probes are needed after auditing the issue, diff, and Owner's same-SHA artifacts (treat external `Run Clues` as hints, never a ceiling). Use `verify-<repo>` (skipping mutating steps) or [runtime-surfaces.md](../create-verification-skill/references/runtime-surfaces.md) (suggest `/create-verification-skill` when repeatedly absent). Audit Owner's same-SHA raw artifacts instead of repeating identical runs (re-run only when evidence is missing, stale, or suspect); `Execution: independent` still requires checks you actually ran, separated from audited artifacts in `- Tested:`. Use temporary local read-only probes to break plausible flaws, delete temp files, and return `[VERDICT: FAIL]` with a minimal repro so the author fixes the root cause and promotes it to a permanent test.
4. **Contract & repo rules**: verify every explicit acceptance criterion with no unrequested scope creep, plus `AGENTS.md`, allowlisted `repo-docs`, and repository conventions. Unmet explicit acceptance criteria are always `Blocking` (`[VERDICT: FAIL]` when fixable, or `[STOP-THE-LINE]` when relaxing the standard requires human re-confirmation) — never downgrade them to `PASS+NOTES`.
5. **PR accuracy**: verify PR Summary / Delivery Receipt claims match the diff.

Reserve `Blocking` (`[VERDICT: FAIL]`) for real engineering, architecture-boundary, privilege, or unmet explicit acceptance-criteria defects; downgrade contrived or unreachable edge cases (such as synthetic extreme inputs, forged archives, or unused optional flags) to `Non-blocking` or omit them. Attach a concrete visual path for every visual/GUI/sim/rendered runtime finding, record honest `Not Covered (Gaps)`, and escalate unexecutable contracts with `[STOP-THE-LINE]`.

## 3. Validate and publish verdict (solo mode)

Draft from the verbatim template, pass `check-verdict.sh` (enforces layout, gate consistency, `Execution`, visuals, and follow-up format), and publish:

```bash
bash <this-skill>/scripts/patch-id.sh --template
bash <this-skill>/scripts/check-verdict.sh <verdict-file>
gh pr comment <pr> -R <owner/repo> --body-file <verdict-file> [--attach <file>#<alt>...]
```

Drop unverified findings, file follow-up issues for `PASS+NOTES` non-blocking items, and reply in `<= 5` lines (verdict, PR link, runtime outcome, gaps, next action).
