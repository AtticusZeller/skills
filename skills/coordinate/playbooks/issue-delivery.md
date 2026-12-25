# Playbook: Issue Delivery

Multi-agent GitHub delivery loop across `design-rfc`, `plan-issue`, `ship-issue`, and `verify-pr`. Coordinator is the sole GitHub publisher and sole human-facing voice.

## Workflow

Use the [dispatch syntax](../SKILL.md#2-worker-lifecycle-via-handoffpy) with the role options below. For explicitly untracked changes, implement and verify directly or delegate the required work under the [local execution contract](local.md). Return the evidence and stop. Read-only planning follows step 1.

1. **Investigate (`plan-issue`)** for a new Issue or a planning request. Align open architecture via `/design-rfc` when needed. Assign a read-only planning Owner. For planning alone return the findings and stop. For an existing Issue verify status and reuse confirmed scope.
2. **Align & open issue**: resolve `NEED-DECISION` with the human. Stop on `NO-ISSUE`. For `OPEN-ISSUE`, review the draft with the human, publish only with permission and wait for `[CONFIRMED]`. Group related issues before dispatch.
3. **Implement (`ship-issue`)**: on a confirmed Issue, switch the planning Owner to `--role ship-issue` on the same thread with `--reply --send --to dispatch:<id>`. If unassigned, follow [ship-issue](../../ship-issue/SKILL.md) directly or delegate a distinct slice. Follow the issue checkout, verification and push gates. Delegated Owners return `delivery-receipt`.
4. **Publish PR & dispatch independent Verifier (`verify-pr`)**: for a batch, integrate the related branches into one combined PR linking all included issues. When checking a batch via `issue-status.sh`, pass `--pr <number>` for each issue. Use `start-task.sh --template` when drafting the PR and update it in place. For first review start one read-only Lead distinct from all Owners by default. For mixed review, assign each requested model a review role in the Lead’s `--overrides`, excluding implementation threads. Use `--role verify-pr --start` with the actual issues before the PR in `--target` (e.g. `org/repo#12, #13 (PR #14)`). Audit `headRefOid` and return `verification-receipt`.
5. **Handle verdict & release**:
   - **On `FAIL`**: apply [Coordinator triage](../SKILL.md#3-batch-related-parallel-work--guard-merges); refresh the PR after fixes (re-integrate if batched), then resume the same Verifier with the new head and evidence.
   - **On `[STOP-THE-LINE]`** (or unmet explicit acceptance criteria requiring a standard change): align with the human, update the issue, and re-confirm before resuming.
   - **On `PASS` / `PASS+NOTES`**: follow [verdict publication](../../verify-pr/SKILL.md#3-validate-and-publish-verdict) when authorized. Send the human the `<= 5`-line Decision Relay and follow runtime teardown instructions.
