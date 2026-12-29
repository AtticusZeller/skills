---
metadata:
  sources: .
  requires-rfc-reviewer: how why
---

# Playbook: Design-first

Follow [Issue Delivery](issue-delivery.md#workflow) for a docs-only PR, with the changes below. Use `--playbook issue-delivery` for Owner handoffs only.

1. **Align before writing.** Ask a second agent (the read-only `plan-issue` Owner) to challenge the proposed contract against the normal workflow and simpler alternatives. Resolve facts together. Ask the human to settle policy choices.
2. **Ship the design.** Once the design work is authorized, resume the Owner to revise the RFC via `/design-rfc` and `/repo-docs`. The Coordinator publishes the PR with `Closes #<docs-issue>`. Reference implementation issues without authorizing implementation or closing them.
3. **Review in parallel.** For first review, dispatch two independent reviewers outside the author group with `handoff.py dispatch --playbook design-first --role rfc-reviewer --target <repo-and-PR> --base <base> --worktree <path> --start`. Both follow the RFC review below on the same `headRefOid`. [Triage findings](../SKILL.md#3-batch-related-parallel-work--guard-merges) against the cited design and repo facts.
4. **Invite human review** only when both reviewers' passing verdicts match the current head SHA and patch ID. Link the PR and the exact sections the human needs to decide on. Answer grouped questions first. Agree on changes before revising the same PR, then resume both reviewers for independent verdicts on the new head.
5. **Stop at design approval.** Merge only with explicit permission. Start a separate Issue Delivery cycle only when the human requests implementation.

## RFC reviewer

Independently read the whole RFC and relevant code read-only. Check the problem against real workflows, simpler alternatives, feasibility, boundaries, interfaces, trade-offs, open decisions and readability. Determine whether the proposed evidence can verify the future design; implementation and runtime results are not prerequisites for design approval.

Return a design decision directly to the Coordinator: `PASS` or `FAIL`, current head SHA and stable patch ID (`git diff <base>...<head> | git patch-id --stable`), cited sections and supporting facts, and any open human choices. Use the worker completion channel, not an implementation verification receipt.
