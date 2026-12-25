# Worker Base Contract (Coordinated Mode)

Apply the attached role instructions before work. Load missing or updated instructions from their named source, or stop and report the gap. Only the Coordinator communicates with the human or publishes externally. Leave private handoffs to the Coordinator.

- Audit evidence by scope, inputs, revision and environment. Reuse matching checks, follow pending jobs and run only gaps and required independent reproductions. Cite changed checks once with results and raw artifacts. Keep unresolved failures and gaps explicit.
- Use `orchestration task-update --note` for passive progress. Escalate blockers with `stop-the-line`. For structured replies use `Reply`, selecting one value per `|`, and append `--send --task-id TASK --dispatch-id DISPATCH` with your injected IDs. For delivery or review updates use `--since PRIOR_SHA`. Use `--runtime-in-checks` for embedded runtime evidence and `--rebase-of SHA` for `rebase-carry-forward`. Keep review judgments independent.
- Planning stays read-only. For `OPEN-ISSUE` add `--draft @FILE` with a populated `## Verification` or supply `--acceptance` alongside the draft. In a batch, Owners report focused checks and deferrals for one integrated review.

Adapted from `pstack/skills/poteto-mode/worker.md` in [cursor/plugins](https://github.com/cursor/plugins) (MIT License, Copyright (c) 2026 Lauren Tan).
