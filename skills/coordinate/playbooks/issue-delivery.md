# Playbook: Issue Delivery

Multi-agent GitHub delivery loop across `design-rfc`, `plan-issue`, `ship-issue`, and `verify-pr`. Coordinator is the sole GitHub publisher and sole human-facing voice. Message schemas live in [issue-delivery-templates.md](../references/issue-delivery-templates.md).

## Decision Boundaries

Keep three decisions independent and never substitute one for another:

1. **Problem reproduced** (Owner investigation fact) does not approve a solution.
2. **Direction & acceptance approved** (human `[CONFIRMED]` comment) — general autonomy ("keep going" / overnight batches) covers routine bugfixes inside existing repo/RFC boundaries only; never use it to change public interfaces, default strategies, project scope, or explicit acceptance criteria without human alignment.
3. **Acceptance criteria satisfied** (Verifier verdict on `headRefOid`) — unmet explicit criteria require fixing or escalating to the human to amend and re-confirm the issue, never silent `PASS+NOTES` relaxation.

## Workflow

1. **Delegate pre-issue investigation (`plan-issue`)**: align open-ended architecture via `/design-rfc` when needed, then dispatch Owner via `handoff.py dispatch --playbook issue-delivery --role plan-issue --start` (auto `--keep-open`). Pass the original user goal, constraints/non-goals/authorization, primary evidence, and separated unverified hypotheses; never prescribe an unverified solution in advance.
2. **Review Plan Receipt & publish confirmed issue**: Owner investigates read-only (running minimal repros/probes when needed) and returns `handoff.py plan-receipt` (`OPEN-ISSUE`, `NO-ISSUE`, or `NEED-DECISION`). Coordinator checks against repo/RFC boundaries (commissioning an independent scout if the premise is risky), aligns direction with the human, creates the issue from `issue-status.sh --template`, and posts `[CONFIRMED]` as a standalone comment (never inside the issue body). Release the worker if closed as `NO-ISSUE`.
3. **Resume the same Owner (`ship-issue`)**: send the confirmed issue number and any discussion deltas back to the kept-open Owner thread via `handoff.py dispatch --playbook issue-delivery --role ship-issue --send --to dispatch:<id>`. Start a fresh Owner only if the original thread is unrecoverable, explicitly handing over primary evidence and confirmed deltas. Owner implements in `issue-<N>`, runs gates, pushes, and returns `delivery-receipt`.
4. **Publish PR**: synthesize Owner's Delivery Receipt into `start-task.sh --template` and open or update the PR on GitHub.
5. **Dispatch independent Verifier (`verify-pr`)**: launch a fresh Verifier isolated from Owner via `handoff.py dispatch --playbook issue-delivery --role verify-pr --start` with original goal, confirmed issue, diff, and Owner artifacts (`--audit`). Treat `--run` as optional clues; Verifier decides independently what checks/probes to run and may challenge the issue premise.
6. **Handle verdict, escalate, and release**:
   - **Routine in-scope probes/re-runs**: Coordinator handles within authorization without interrupting the human.
   - **On `FAIL` (`unmet-fix` or blocking defect)**: route Verifier's receipt back to the same Owner internally (keep intermediate `FAIL` rounds off the PR timeline); once re-pushed, refresh PR and re-verify on the new SHA.
   - **On `[STOP-THE-LINE]` or `unmet-needs-human`**: escalate to the human for direction, scope, or acceptance-criteria changes; update the issue and post a new `[CONFIRMED]` comment before resuming.
   - **On `PASS` / `PASS+NOTES` (`all-met`)**: distill Verifier's receipt faithfully into `patch-id.sh --template`, validate with `check-verdict.sh`, post the final comment (attaching visuals), open follow-up issues, confirm `issue-status.sh` reports `confirmation=confirmed`, `stop_the_line=none`, `verdict_matches_head=yes`, and zero warnings, merge only within human merge authorization (otherwise send the `<= 5`-line Decision Relay), then run `orca orchestration worker-release --dispatch <id>` for kept-open workers.
