# Playbook: Design-first

Follow [Issue Delivery](issue-delivery.md#workflow) for a docs-only PR, with the changes below. Use `--playbook issue-delivery` for all `handoff.py` calls.

1. **Align before writing.** Have a second agent (`plan-issue`, read-only) challenge the proposed contract against the normal workflow and simpler alternatives. Resolve factual disagreements from evidence. Leave policy choices to the human.
2. **Ship only the design.** Confirm the documentation issue with the human. Resume the Owner to revise the RFC via `/design-rfc` and `/repo-docs`. The Coordinator publishes the PR with `Closes #<docs-issue>`. Reference any implementation issue without closing it or changing its approval status.
3. **Review in parallel.** Dispatch two fresh read-only `/verify-pr` reviewers, independent of the authors and each other, against the same `headRefOid`. Both check the contract and whether a new reader can follow the workflow. Collect both receipts independently.
4. **Hand off for human review.** Apply [Coordinator triage](../SKILL.md#3-batch-related-parallel-work--guard-merges). Only present the design for approval when both passing verdicts match the current head SHA and patch ID. Give the human the PR, the key section links, and any remaining decisions. Take questions in batches, agree on the edits, then update the same PR and repeat both reviews on the new head.
5. **Stop at the design boundary.** Merge only on explicit approval. Approval of the RFC does not authorize code changes. When the human requests implementation, start a separate Issue Delivery cycle from the approved contract.
