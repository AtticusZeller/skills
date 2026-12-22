# Playbook: Design-first

Follow [Issue Delivery](issue-delivery.md#workflow) for a docs-only PR, with the changes below. Use `--playbook issue-delivery` for all `handoff.py` calls.

1. **Align before writing.** Ask a second agent (the read-only `plan-issue` Owner) to challenge the proposed contract against the normal workflow and simpler alternatives. Resolve facts together. Ask the human to settle policy choices.
2. **Ship the design.** After the human confirms the docs issue, resume the Owner to revise the RFC via `/design-rfc` and `/repo-docs`. The Coordinator publishes the PR with `Closes #<docs-issue>`. Only reference implementation issues; leave their approval and closure to a separate decision.
3. **Review in parallel.** Dispatch two fresh, independent `/verify-pr` reviewers outside the author group. Both check the same `headRefOid` read-only for correctness and readability. [Triage findings](../SKILL.md#3-batch-related-parallel-work--guard-merges) against the cited artifact. If evidence is missing, request it before proposing a fix.
4. **Invite human review** only when both reviewers' passing verdicts match the current head SHA and patch ID. Link the PR and the exact sections the human needs to decide on. Answer grouped questions first. Agree on changes before revising the same PR, then repeat both reviews on the new head.
5. **Stop at design approval.** Merge only with explicit permission. Start a separate Issue Delivery cycle only when the human requests implementation.
