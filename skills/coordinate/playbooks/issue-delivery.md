# Playbook: Issue Delivery

Multi-agent GitHub delivery loop across `design-rfc`, `plan-issue`, `ship-issue`, and `verify-pr`. Coordinator is the sole GitHub publisher and sole human-facing voice. Send agent-to-agent messages via `../scripts/handoff.py` (`--playbook issue-delivery`); schemas and the human-facing Decision Relay live in [issue-delivery-templates.md](../references/issue-delivery-templates.md).

## Workflow

1. **Design & plan**: align architecture via `/design-rfc` when needed, draft the implementation issue via `/plan-issue` (`issue-status.sh --template`), share only the issue link with the human, and wait for `[CONFIRMED]`.
2. **Dispatch Owner (`/ship-issue`)**: send the Dispatch Brief. Owner works inside the `issue-<N>` worktree (`start-task.sh`), runs gates, pushes `issue-<N>`, and returns a Delivery Receipt.
3. **Publish PR**: synthesize Owner's Delivery Receipt into the PR body (`start-task.sh --template`) and open or update the PR on GitHub.
4. **Dispatch independent Verifier (`/verify-pr`)**: send a worker distinct from Owner the Dispatch Brief for `headRefOid`, splitting `Overrides` into **Run** (uncovered, adversarial, held-out checks) and **Audit** (Owner's runtime `head_sha` and artifact paths, if any). Verifier audits `headRefOid` read-only via `/verify-pr` and returns a Verification Receipt.
5. **Handle verdict & relay to human**:
   - **On `FAIL`**: route Verifier's receipt straight back to Owner internally (keep intermediate `FAIL` rounds off the PR timeline); once Owner re-pushes, refresh the PR and re-verify.
   - **On `PASS` / `PASS+NOTES`**: distill Verifier's receipt faithfully into `patch-id.sh --template`, validate with `check-verdict.sh`, post the final comment (attaching visuals), open any follow-up issues, and send the human the `<= 5`-line Decision Relay.
   - **On `[STOP-THE-LINE]`**: align with the human, update the issue to the current plan, and re-confirm before resuming.
