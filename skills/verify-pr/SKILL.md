---
name: verify-pr
description: Independent Verifier and Reviewer for a ready pull request on headRefOid. Audits architecture and layer ownership, realistic functionality, correctness, performance, contract/rule compliance, and PR accuracy without duplicating green CI, then outputs a validated verdict (or receipt under /coordinate). Run by an agent distinct from the PR author. Use for /verify-pr on a ready pull request.
disable-model-invocation: true
---

# Verify PR

As Lead Verifier, stay independent of all PR authors and strictly read-only on `headRefOid`. Start cold on first review. Under `/coordinate`, return a Verification Receipt instead of writing to GitHub.

## 1. Entry state, CI trust, and rebase carry-forward

Fetch issue, PR metadata, and diff via `gh`. Proceed when the issue is `OPEN` and `[CONFIRMED]` (no open `[STOP-THE-LINE]`), the PR is `OPEN` and non-draft, and CI is green or unconfigured. Bind the verdict to `headRefOid` and compute `patch_id`:

```bash
bash <this-skill>/scripts/patch-id.sh --repo <path> --base <remote>/<base> --head <head-sha> [--compare <prior-patch-id>]
```

Before running anything, map `AGENTS.md` gates and acceptance scenarios to green CI or original artifacts from any executor. Check clean head, inputs, environment and actual output against the expected behavior. Run only uncovered or invalidated checks and explicitly required independent reproductions. Use a provable complement for partial coverage, otherwise the full affected gate. A failed gate means `[VERDICT: FAIL]`.
Carry forward a prior Verifier `PASS`/`PASS+NOTES` (`rebase_of`, `Execution: rebase-carry-forward`, skipping §2) only when `--compare` exits `0`, gates are green, and the base diff does not affect the PR's runtime behavior.

## 2. Review one head

Check out `headRefOid`. On first review read the confirmed issue, changed files in full and [review lenses](references/review-lenses.md). Allocate attention in this order: architecture and layer ownership → realistic end-to-end functionality → correctness and real-artifact evidence → performance and efficiency → contract, soft rules and docs. This sets review priorities, not severity or dispatch order.

- **First review:** cover all three lenses yourself only for small, clearly low-risk changes. Otherwise dispatch `architecture`, `correctness` and `contract` in parallel.
- **After FAIL:** keep the original review mode even for a small fix. Review the delta and its impact. Resume only affected specialists on the new head with fresh receipts (solo: recheck those lenses yourself). Audit post-fix runs first. Keep earlier scoped results only when the diff proves their inputs and dependencies unchanged and the gate permits it. Never relabel an old run as new-head evidence.
- **Lead:** independently judge primary workflows end-to-end in the default environment. When matching evidence covers them, issue the verdict without rerunning tests, scripts or CLI probes. For gaps, exercise the real integration and inspect outputs and diffs (`/principle-prove-it-works`, `verify-<repo>` or [runtime-surfaces.md](../create-verification-skill/references/runtime-surfaces.md)).
- **Evidence:** distinguish your runs from audited results in `Tested`. Record unavailable real-world paths in `Not Covered (Gaps)`. Cite the contract and source location for static defects. For runtime failures, retain the command, inputs, expected vs actual result and raw artifact outside temporary review directories until resolved. Share internal paths only through private handoffs.

**Local review receipts:** Before dispatching any subagent, run `python3 <this-skill>/scripts/review-receipt.py init --head-sha <sha>` once per round. Use the same absolute script path and `--dir <returned-dir> --head-sha <sha>` for every command below.

1. Start independent general-purpose subagents with Python and a shared filesystem for new roles or unrecoverable threads. Keep them read-only except for [their own receipts](references/review-lenses.md#internal-return-only). Supply the issue, summary, base, checkout, absolute lens path and assigned command (`review --role <role>` for specialists); on resumption send only changes and the current round's command.
2. After completion, use `collect --roles architecture correctness contract` for just the dispatched roles. Rely on collected JSON, not transcripts. Replace missing, invalid or unsupported reports; a file alone cannot clear a failed or refused task. Cover unavailable lenses yourself and disclose the fallback.
3. In either mode, deduplicate and number all candidate `Blocking` findings, including your own. Send candidates to a fresh independent **Challenger** (resume for follow-ups) to run `challenge --finding-id <n> --finding <text>` for each. Then run `collect --finding-ids <n> ...`. Check each finding and disposition against evidence, never by vote. Escalate unavailable independent challenge, unresolved material disputes or unexecutable contracts via `[STOP-THE-LINE]`.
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
