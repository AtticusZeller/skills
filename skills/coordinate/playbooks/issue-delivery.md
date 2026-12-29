---
metadata:
  sources-plan-issue: plan-issue
  sources-ship-issue: ship-issue
  sources-verify-pr: verify-pr
---

# Playbook: Issue Delivery

Multi-agent GitHub delivery loop across `design-rfc`, `plan-issue`, `ship-issue`, and `verify-pr`. Coordinator is the sole GitHub publisher and sole human-facing voice.

## Workflow

Use the [dispatch syntax](../SKILL.md#2-worker-lifecycle-via-handoffpy) with the role options below. For implementation or review authorized without a GitHub Issue, follow [issue-free](issue-free.md). Read-only planning follows step 1.

1. **Investigate (`plan-issue`)** for a new Issue or a planning request. Align open architecture via `/design-rfc` when needed. Assign a read-only planning Owner. For planning alone return the findings and stop. For an existing Issue check its state and compare its scope with the user’s request.
2. **Record the task**: For `OPEN-ISSUE`, record scope and acceptance criteria when authorized, then proceed within the requested scope. Stop on `NO-ISSUE`. For `NEED-DECISION`, surface only the unresolved choice and its impact. Group related issues before dispatch.
3. **Implement (`ship-issue`)**: for authorized work on an open, unblocked Issue, switch the planning Owner to `--role ship-issue` on the same thread with `--reply --send --to dispatch:<id>`. If unassigned, follow [ship-issue](../../ship-issue/SKILL.md) directly or delegate a distinct slice. Follow the issue checkout, verification and push gates. Delegated Owners return `delivery-receipt`.
4. **Publish PR & dispatch independent Verifier (`verify-pr`)**: for a batch, integrate the related branches into one combined PR linking all included issues. When checking a batch via `issue-status.sh`, pass `--pr <number>` for each issue. Use `start-task.sh --template` when drafting the PR and update it in place. For first review start one read-only Lead distinct from all Owners by default. For mixed review, assign each requested model a review role in the Lead’s `--overrides`, excluding implementation threads. Use `--role verify-pr --start` with the actual issues before the PR in `--target` (e.g. `org/repo#12, #13 (PR #14)`). Audit `headRefOid` and return `verification-receipt`.
5. **Handle verdict & release**:
   - **On `FAIL`**: apply [Coordinator triage](../SKILL.md#3-batch-related-parallel-work--guard-merges); refresh the PR after fixes (re-integrate if batched), then resume the same Verifier with the new head and evidence.
   - **On `[STOP-THE-LINE]`**: resolve factual blockers from evidence. Escalate only decisions beyond the authorized scope. For a recorded stop, post `[RESOLVED]` with evidence when permitted. Resume the original Owner once unblocked.
   - **On `PASS` / `PASS+NOTES`**: follow [verdict publication](../../verify-pr/SKILL.md#3-validate-and-publish-verdict) when authorized. Send the human the `<= 5`-line Decision Relay and follow runtime teardown instructions.

## Decision Relay (`<= 5` lines)

- Verdict: `[VERDICT: PASS|PASS+NOTES|FAIL]` — `<PR URL>`
- Runtime Evidence: `<1-line scenario outcome + clickable visual link(s) or N/A — <reason>>`
- Not Covered (Gaps): `<gaps or None.>`
- Findings: `<blocking/non-blocking summary with clickable visual link per visual finding, or None.>`
- Human Decision: `<Ready to merge | specific choice or extra scenario>`
