# Playbook: Issue Delivery

Multi-agent GitHub delivery loop across `design-rfc`, `plan-issue`, `ship-issue`, and `verify-pr`. Coordinator is the sole GitHub publisher and sole human-facing voice.

## Workflow

For explicitly untracked work, perform the authorized change and checks directly. Delegate only a requested or necessary slice or independent review via `handoff.py dispatch --playbook local --role owner|verifier` with the [local execution contract](local.md). Return the evidence and stop. Read-only planning always follows step 1.

1. **Investigate (`plan-issue`)** for a new Issue or a planning request. Align open architecture via `/design-rfc` when needed. Assign the planning Owner via [worker lifecycle](../SKILL.md#2-worker-lifecycle-via-handoffpy). For planning alone return the findings and stop. For an existing Issue verify status and reuse confirmed scope.
2. **Align & open issue**: resolve `NEED-DECISION` with the human. Stop on `NO-ISSUE`. For `OPEN-ISSUE`, review the draft with the human, publish only with permission and wait for `[CONFIRMED]`. Group related issues before dispatch.
3. **Implement (`ship-issue`)**: on a confirmed Issue, resume the original Owner via `handoff.py dispatch --playbook issue-delivery --role ship-issue --reply --send --to dispatch:<id>`. If unassigned, follow [ship-issue](../../ship-issue/SKILL.md) directly or delegate a distinct slice. Follow the issue checkout, verification and push gates. Delegated Owners return `delivery-receipt`.
4. **Publish PR & dispatch independent Verifier (`verify-pr`)**: for a batch, integrate the related branches into one combined PR linking all included issues; use `start-task.sh --template` when drafting the PR and update it in place. For first review start one read-only Lead distinct from all Owners by default. For mixed review, assign each requested model a review role in the Lead’s `--overrides`, excluding implementation threads. Use `--role verify-pr --start --target "org/repo#12, #13 (PR #14)" --evidence <checks>` with the actual issue(s) first and PR in parentheses. Audit `headRefOid` and return `verification-receipt`.
5. **Handle verdict & release**:
   - **On `FAIL`**: apply [Coordinator triage](../SKILL.md#3-batch-related-parallel-work--guard-merges); refresh the PR after fixes (re-integrate if batched), then resume the same Verifier with the new head and evidence.
   - **On `[STOP-THE-LINE]`** (or unmet explicit acceptance criteria requiring a standard change): align with the human, update the issue, and re-confirm before resuming.
   - **On `PASS` / `PASS+NOTES`**: publish the Verifier’s decision via [verdict publication](../../verify-pr/SKILL.md#3-validate-and-publish-verdict), send the human the `<= 5`-line Decision Relay and follow runtime teardown instructions.
