# Playbook: Issue Delivery

Multi-agent GitHub delivery loop across `design-rfc`, `plan-issue`, `ship-issue`, and `verify-pr`. Coordinator is the sole GitHub publisher and sole human-facing voice. Message schemas live in [issue-delivery-templates.md](../references/issue-delivery-templates.md).

## Workflow

1. **Delegate investigation (`plan-issue`)**: align open-ended architecture via `/design-rfc` when needed, then start an Owner via `handoff.py dispatch --playbook issue-delivery --role plan-issue --start`. Owner investigates read-only and returns `handoff.py plan-receipt` (may recommend `NO-ISSUE`).
2. **Align & open issue**: review the Plan Receipt with the human, create the issue from `issue-status.sh --template`, and wait for `[CONFIRMED]` (or release the worker if closed as `NO-ISSUE`). Group related parallel issues into one batch before dispatch.
3. **Resume the same Owner (`ship-issue`)**: continue the original Owner thread via `handoff.py dispatch --playbook issue-delivery --role ship-issue --send --to dispatch:<id>` (start a fresh Owner only if the thread is unrecoverable). Owner implements in `issue-<N>`, runs required gates (or focused checks plus deferred-check notes in a batch), pushes, and returns `delivery-receipt`.
4. **Publish PR & dispatch independent Verifier (`verify-pr`)**: for a batch, integrate the related branches into one combined PR linking all included issues; publish/update the PR from `start-task.sh --template`. Start one fresh Verifier distinct from all Owners via `handoff.py dispatch --playbook issue-delivery --role verify-pr --start` (`--run` is optional; Verifier decides independently what checks to run) to audit `headRefOid` read-only and return `verification-receipt`.
5. **Handle verdict & release**:
   - **On `FAIL`**: Coordinator triages every finding first by review priority (architecture/layer ownership, realistic functionality, correctness, efficiency) and real-world likelihood—route only verified, worthwhile defects back to the affected Owner(s) internally (keep intermediate `FAIL` rounds off the PR timeline), and hold speculative or out-of-layer suggestions for human decision instead of forwarding raw receipts; once re-pushed, refresh the PR (re-integrating if batched) and run targeted re-verification.
   - **On `[STOP-THE-LINE]`** (or unmet explicit acceptance criteria requiring a standard change): align with the human, update the issue, and re-confirm before resuming.
   - **On `PASS` / `PASS+NOTES`**: distill Verifier's receipt faithfully into `patch-id.sh --template`, validate with `check-verdict.sh`, post the final comment (attaching visuals), open any follow-up issues, send the human the `<= 5`-line Decision Relay, and release kept-open workers via `orca orchestration worker-release --dispatch <id>`.
