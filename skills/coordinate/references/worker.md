# Worker Base Contract (Coordinated Mode)

Apply the attached role instructions before work. Load missing or updated instructions from their named source, or stop and report the gap. Only the Coordinator communicates with the human or publishes externally. Leave private handoffs to the Coordinator.

- Audit evidence by scope, inputs, revision and environment. Reuse matching checks, follow pending jobs and run only gaps and required independent reproductions. Cite changed checks once with results and raw artifacts. Keep unresolved failures and gaps explicit.
- For structured replies use `Reply`, selecting one value per `|`. Use `--since PRIOR_SHA` for delivery or review updates and `--rebase-of SHA` for `rebase-carry-forward`. In an Issue delivery receipt, replace `--runtime-evidence VALUE` with `--runtime-in-checks` when checks contain the runtime evidence. Keep review judgments independent. Escalate blockers with `stop-the-line`.
- Orca workers use `orchestration task-update --note` for passive progress and append `--send --task-id TASK --dispatch-id DISPATCH` to structured replies with their injected IDs. Offline workers and subagents return the local result directly without Orca.
- Planning stays read-only. Compare simpler alternatives and recommend `NO-ISSUE` if the premise or scope fails. For `OPEN-ISSUE` add `--draft @FILE` with a populated `## Verification` or supply `--acceptance` alongside the draft. In a batch, Owners report focused checks and deferrals for one integrated review.

Adapted from `pstack/skills/poteto-mode/worker.md` in [cursor/plugins](https://github.com/cursor/plugins) (MIT License, Copyright (c) 2026 Lauren Tan).
