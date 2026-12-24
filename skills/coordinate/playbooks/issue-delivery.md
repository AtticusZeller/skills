# Playbook: Issue Delivery

Multi-agent GitHub delivery loop across `design-rfc`, `plan-issue`, `ship-issue`, and `verify-pr`. Coordinator is the sole GitHub publisher and sole human-facing voice. Message schemas live in [issue-delivery-templates.md](../references/issue-delivery-templates.md).

## Workflow

1. **Delegate investigation (`plan-issue`)**: align open-ended architecture via `/design-rfc` when needed, then assign an Owner via [worker lifecycle](../SKILL.md#2-worker-lifecycle-via-handoffpy). Owner investigates read-only and returns `handoff.py plan-receipt` (may recommend `NO-ISSUE`).
2. **Align & open issue**: review the Plan Receipt with the human, create the issue from `issue-status.sh --template`, and wait for `[CONFIRMED]` (or release the worker if closed as `NO-ISSUE`). Group related parallel issues into one batch before dispatch.
3. **Resume the same Owner (`ship-issue`)**: continue the original Owner thread via `handoff.py dispatch --playbook issue-delivery --role ship-issue --send --to dispatch:<id>`. Owner implements in `issue-<N>`, covers required gates (or focused checks plus deferred-check notes in a batch), pushes, and returns `delivery-receipt`.
4. **Publish PR & dispatch independent Verifier (`verify-pr`)**: for a batch, integrate the related branches into one combined PR linking all included issues; publish/update the PR from `start-task.sh --template`. For first review start one read-only Verifier distinct from all Owners. Use `--role verify-pr --start --target "org/repo#12, #13 (PR #14)" --evidence <checks>` with the actual issue(s) first and PR in parentheses. Audit `headRefOid` and return `verification-receipt`.
5. **Handle verdict & release**:
   - **On `FAIL`**: apply [Coordinator triage](../SKILL.md#3-batch-related-parallel-work--guard-merges); once accepted fixes re-push (or disputed blockers return for recheck), refresh the PR (re-integrating if batched) and resume the Verifier for targeted re-verification.
   - **On `[STOP-THE-LINE]`** (or unmet explicit acceptance criteria requiring a standard change): align with the human, update the issue, and re-confirm before resuming.
   - **On `PASS` / `PASS+NOTES`**: distill Verifier's receipt faithfully into `patch-id.sh --template`, validate with `check-verdict.sh`, post the final comment (attaching visuals), open any follow-up issues, send the human the `<= 5`-line Decision Relay, and release kept-open workers.
