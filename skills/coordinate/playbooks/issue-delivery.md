# Playbook: Issue Delivery

Multi-agent GitHub delivery loop across `design-rfc`, `plan-issue`, `ship-issue`, and `verify-pr`. Coordinator is the sole GitHub publisher (RFCs, issues, PRs, final verdict comments, follow-up issues) and sole human-facing voice. Message schemas live in [issue-delivery-templates.md](../references/issue-delivery-templates.md).

## Workflow

1. **Design & plan**: align architecture via `/design-rfc` when needed, draft the implementation issue via `/plan-issue` (`issue-status.sh --template`), share only the issue link with the human, and wait for `[CONFIRMED]`.
2. **Dispatch Owner (`/ship-issue`)**: send the Dispatch Brief. Owner implements inside the `issue-<N>` worktree (`start-task.sh`), runs repo checks, pushes `issue-<N>`, and returns a Delivery Receipt.
3. **Publish PR**: synthesize Owner's Delivery Receipt into a concise PR body (`start-task.sh --template`) and open or update the PR on GitHub (triggering CI).
4. **Dispatch independent Verifier (`/verify-pr`)**: send a worker distinct from Owner the Dispatch Brief for `headRefOid`. Verifier works read-only via `/verify-pr`, computes `patch_id` (`patch-id.sh`), and applies `/verify-pr` §1 first. If a prior Verifier verdict qualifies for carry-forward, report that verdict with `rebase_of`; for a full §2 audit, report the two Overrides scopes separately:
   - **Audit**: forward Owner's exact `head_sha`, covered scenarios, and local raw artifact paths. Audit complete same-head evidence instead of repeating those expensive runs.
   - **Run**: specify uncovered checks, adversarial/negative probes, and unseen held-out scenarios. Re-run affected scenarios on `headRefOid` if the Owner artifacts record a different SHA, evidence is missing or incomplete, or the audit raises doubts.
5. **Handle verdict & relay to human**:
   - On `FAIL`: route Verifier's detailed receipt straight back to Owner internally (keep intermediate `FAIL` rounds off the PR timeline); once Owner re-pushes, refresh the PR and re-verify.
   - On `PASS` or `PASS+NOTES`: distill Verifier's receipt into the human-facing verdict (`patch-id.sh --template`), keeping `[VERDICT]`, `head_sha`, `patch_id`, `Execution`, `Not Covered (Gaps)`, and Findings faithful to Verifier's result; validate with `check-verdict.sh`, post the final comment (attaching visuals), open any follow-up issues, and send the human the `<= 5`-line Decision Relay.
   - On `[STOP-THE-LINE]` (returned by a worker via template 4 when a confirmed assumption breaks or required verification cannot execute): align with the human, update the issue to the current plan, and re-confirm before resuming.
