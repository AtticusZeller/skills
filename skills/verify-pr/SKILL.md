---
name: verify-pr
description: Independent Verifier and Reviewer for a ready pull request on headRefOid. Audits architecture and layer ownership, realistic functionality, correctness, performance, contract/rule compliance, and PR accuracy without duplicating green CI, then outputs a validated verdict (or receipt under /coordinate). Run by an agent distinct from the PR author. Use for /verify-pr on a ready pull request.
disable-model-invocation: true
---

# Verify PR

As Lead Verifier (distinct from all PR authors), audit a ready PR cold on first review, strictly read-only on `headRefOid` (never commit or push to the PR branch). Under `/coordinate`, return a Verification Receipt instead of writing to GitHub.

## 1. Entry state, CI trust, and rebase carry-forward

Fetch issue, PR metadata, and diff via `gh`. Proceed when the issue is `OPEN` and `[CONFIRMED]` (no open `[STOP-THE-LINE]`), the PR is `OPEN` and non-draft, and CI is green or unconfigured. Bind the verdict to `headRefOid` and compute `patch_id`:

```bash
bash <this-skill>/scripts/patch-id.sh --repo <path> --base <remote>/<base> --head <head-sha> [--compare <prior-patch-id>]
```

For `AGENTS.md` static checks and tests, credit green CI on `headRefOid` and inspect original local results for gates CI doesn't cover, including when CI is absent. Require the same clean head, command scope and environment. Run only missing or invalidated gates and required independent reproductions; a failed gate means `[VERDICT: FAIL]`. Carry forward a prior Verifier `PASS`/`PASS+NOTES` (`rebase_of`, `Execution: rebase-carry-forward`, skipping §2) only when `--compare` exits `0`, gates are green, and the base diff does not affect the PR's runtime behavior.

## 2. Review one head

Check out `headRefOid`. On first review read the confirmed issue, changed files in full and [review lenses](references/review-lenses.md). Allocate attention in this order: architecture and layer ownership → realistic end-to-end functionality → correctness and real-artifact evidence → performance and efficiency → contract, soft rules and docs. This sets review priorities, not severity or dispatch order.

- **First review:** cover all three lenses yourself only for small, clearly low-risk changes. Otherwise dispatch `architecture`, `correctness` and `contract` in parallel.
- **After FAIL:** keep the original review mode even for a small fix. Review the delta and its impact. Resume only the affected specialists with the new head and a new receipt directory (in solo mode, recheck those lenses yourself). Recheck affected runtime paths.
- **Lead:** exercise primary workflows end-to-end across module boundaries in the default environment. Test promised integrations, not speculative combinations of environment variables, non-default modes or synthetic configurations. Run the actual software or CLI for missing scenarios and inspect outputs and diffs (`/principle-prove-it-works`, `verify-<repo>` or [runtime-surfaces.md](../create-verification-skill/references/runtime-surfaces.md)).
- **Runtime evidence:** audit the Owner's valid same-SHA raw artifacts instead of repeating identical runs. For `Execution: independent`, distinguish your runs from audited artifacts in `Tested`. Record unreproduced hardware or real-world paths in `Not Covered (Gaps)` rather than substituting contrived mocks. Clean up temporary files.

**Local review receipts:** Before dispatching any subagent, run `python3 <this-skill>/scripts/review-receipt.py init --head-sha <sha>` once per round. Use the same absolute script path and `--dir <returned-dir> --head-sha <sha>` for every command below.

1. Start independent general-purpose subagents with Python and a shared filesystem for new roles or unrecoverable threads. Keep them read-only except for [their own receipts](references/review-lenses.md#internal-return-only). Supply the issue, summary, base, checkout, absolute lens path and assigned command (`review --role <role>` for specialists); on resumption send only changes and the current round's command.
2. After completion, use `collect --roles architecture correctness contract` for just the dispatched roles. Rely on collected JSON, not transcripts. Replace missing, invalid or unsupported reports; a file alone cannot clear a failed or refused task. Cover unavailable lenses yourself and disclose the fallback.
3. In either mode, deduplicate and number all candidate `Blocking` findings, including your own. For any candidates, use a fresh independent **Challenger** on first challenge and resume that thread for follow-ups. Have it run `challenge --finding-id <n> --finding <text>` for each. Then run `collect --finding-ids <n> ...`. Check each finding and disposition against evidence, never by vote. Escalate unavailable independent challenge, unresolved material disputes or unexecutable contracts via `[STOP-THE-LINE]`.
4. After adjudication or abort, remove only this round's directory once workers finish.

**Verdict bar:** PASS promptly when all five checks hold in the default environment and stated scope. Block on even one substantiated contract violation, broken boundary, wrong behavior, real safety defect (including rare high-impact bugs) or proven efficiency regression. Exclude style preferences, out-of-scope issues and unverified claims at every severity. Keep minor findings non-blocking or omit them. Give a concrete artifact path for each visual finding (GUI, simulation or rendered output) and report honest gaps.

## 3. Validate and publish verdict (direct invocation only)

After adjudication, fill the verbatim template and validate the final verdict with `check-verdict.sh`. Publish that exact file, or return its contents unchanged when asked for a draft only:

```bash
bash <this-skill>/scripts/patch-id.sh --template
bash <this-skill>/scripts/check-verdict.sh <verdict-file>
gh pr comment <pr> -R <owner/repo> --body-file <verdict-file> [--attach <file>#<alt>...]
```

File follow-up issues for `PASS+NOTES` non-blocking items. After publishing, reply in `<= 5` lines (verdict, PR link, runtime outcome, gaps, next action).
