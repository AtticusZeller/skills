---
name: verify-pr
description: Independent Adversarial Verifier and Reviewer for a ready pull request on headRefOid. Audits architecture, test rigor, runtime behavior, contract/rule compliance, and PR accuracy without duplicating green CI, then outputs a validated verdict (or receipt under /coordinate). Run by an agent distinct from the PR author. Use for /verify-pr on a ready pull request.
disable-model-invocation: true
---

# Verify PR

Independent Adversarial Verifier and Reviewer (distinct from the PR author): audit a ready pull request cold on `headRefOid` across five prioritized layers to catch blind spots that the author and CI miss. Stay strictly read-only on the PR branch (never commit or push to it). Under `/coordinate`, return a Verification Receipt instead of posting to GitHub.

## 1. Entry state, CI trust, and rebase patch-id

Fetch issue, PR, and diff (`gh issue view <issue> -R <owner/repo> --json title,state,body,comments`, `gh pr view <pr> -R <owner/repo> --json number,state,isDraft,baseRefName,headRefName,headRefOid,body,comments,reviews,statusCheckRollup`, `gh pr diff <pr> -R <owner/repo>`). Proceed when the issue is `OPEN` and `[CONFIRMED]` with no open `[STOP-THE-LINE]`, PR is `OPEN` and non-draft, and CI is green or unconfigured. Bind the verdict to `headRefOid`.

```bash
bash <this-skill>/scripts/patch-id.sh --repo <path> --base <remote>/<base> --head <head-sha> [--compare <prior-patch-id>]
```

If `--compare` against a prior `PASS` or `PASS+NOTES` `patch_id` exits `0` and CI (or local fallback when unconfigured) is green, carry forward the verdict (`rebase_of`, `Execution: rebase-carry-forward`). Otherwise, when `statusCheckRollup` is green on `headRefOid`, trust CI for static checks and existing tests (run only missing required repo gates); when CI is unconfigured, run target-repo `AGENTS.md` static/test gates once as a silent fallback (`[VERDICT: FAIL]` on failure).

## 2. Audit cold in priority order

Read the confirmed issue and changed files in full (not only hunks), check out `headRefOid` locally, and audit in order:

1. **Architecture (highest)**: reject local symptom patches, unscoped hardcoding, or leftover shims when the root cause needs cleaner boundaries or a new module/abstraction.
2. **Test rigor**: expose shallow happy-path-only tests or over-mocked assertions that pass even when real behavior breaks.
3. **Runtime & read-only probes**: test real user paths and author-missed edge, error, and state cases via `verify-<repo>` (skipping mutating steps) or [runtime-surfaces.md](../create-verification-skill/references/runtime-surfaces.md) (suggest `/create-verification-skill` as a non-blocking follow-up when repeatedly absent).
   - For expensive or scarce runtime checks (GPU, simulator, hardware), audit the author's local raw artifacts first. Match their recorded `head_sha` to the exact `headRefOid` and their paths to the covered scenarios; check the claimed invariants against raw logs, metrics, doctor output, and keyframes as applicable. When the evidence is complete and consistent, count those scenarios as audited and skip identical runs.
   - Independently re-run each affected scenario on the current head if artifacts are missing, incomplete or unreadable, the `headRefOid` changed, or the audit reveals a discrepancy or suspicious signal. Spend the remaining runtime budget on uncovered checks, adversarial/negative probes, and unseen held-out tasks.
   - Reserve `Execution: independent` for checks you actually ran. In `- Tested:`, distinguish author artifacts you audited from incremental probes or required re-runs you executed and their outcomes. An artifact audit or pasted PR text alone cannot establish independent execution.
   - Write and run temporary local read-only probes to challenge plausible flaws, then delete temp files. If a probe breaks the change, return `[VERDICT: FAIL]` with the minimal repro so the author fixes the root cause and promotes it to a permanent test.
4. **Contract & repo rules**: verify all confirmed issue criteria are met with no unrequested scope creep, and check compliance with `AGENTS.md`, allowlisted `repo-docs`, and repository soft rules.
5. **PR accuracy (human-facing)**: verify PR Summary / Delivery Receipt claims match the actual diff.

Classify broken architecture/shortcuts, false-confidence tests hiding real defects, provably wrong behavior, or blocked required runtime (`Execution: blocked (<reason>)`) as `Blocking` (`[VERDICT: FAIL]`). Every runtime finding on visual, GUI, simulation, rendered, or perceptual surfaces (especially under `FAIL` and `PASS+NOTES`) MUST attach a concrete screenshot, keyframe, or overlay image path tied to that finding (and inline it in solo PR comments); only purely non-visual CLI or text surfaces may state an explicit `N/A — <reason>`. Record incremental metrics, visuals, and honest `Not Covered (Gaps)`. Escalate unexecutable contracts with `[STOP-THE-LINE]`.

## 3. Validate and publish verdict (solo mode)

In solo mode (no Coordinator), draft from the verbatim skeleton (no `<details>`, no passing command logs, keep `- Tested:` high-level), validate, and post with inline visuals:

```bash
bash <this-skill>/scripts/patch-id.sh --template
bash <this-skill>/scripts/check-verdict.sh <verdict-file>
gh pr comment <pr> -R <owner/repo> --body-file <verdict-file> [--attach <file>#<alt>...]
```

Drop unverified findings, attach per-finding screenshots/keyframes/overlays inline for visual runtime findings, file `follow-up: #<issue>` for every `Non-blocking` note under `PASS+NOTES`, and reply in chat in `<= 5` lines (verdict, gaps, findings with visual links, human decision).
