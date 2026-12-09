# Playbook: Issue Delivery

Multi-agent GitHub delivery loop across `design-rfc`, `plan-issue`, `ship-issue`, and `verify-pr`. Coordinator is the sole GitHub publisher (RFCs, issues, PRs, final verdict comments, follow-up issues) and sole human-facing voice.

## Workflow

1. **Design & plan**: align architecture via `/design-rfc` when needed, draft the implementation issue via `/plan-issue` (using `issue-status.sh --template`), share only the issue link with the human, and wait for `[CONFIRMED]`.
2. **Dispatch Owner (`/ship-issue`)**: send the Dispatch Brief below. Owner implements inside the `issue-<N>` worktree (`start-task.sh`), runs repo checks, pushes `issue-<N>`, and returns a Delivery Receipt.
3. **Publish PR**: synthesize Owner's Delivery Receipt into a concise PR body (`start-task.sh --template`) and open or update the PR on GitHub (triggering CI).
4. **Dispatch independent Verifier (`/verify-pr`)**: send an independent worker (distinct from Owner) the Dispatch Brief against the PR head. Verifier audits `headRefOid` read-only, runs static/test checks and multi-scenario runtime verification, computes `patch_id` (`patch-id.sh`), and returns a detailed Verification Receipt.
5. **Handle verdict & relay to human**:
   - On `FAIL`: route Verifier's detailed receipt straight back to Owner internally (keep intermediate `FAIL` rounds off the PR timeline); once Owner re-pushes, refresh the PR and re-verify.
   - On `PASS` or `PASS+NOTES`: distill Verifier's receipt into the human-facing verdict (`patch-id.sh --template`), keeping `[VERDICT]`, `head_sha`, `patch_id`, `Execution`, `Not Covered (Gaps)`, and Findings faithful to Verifier's result; validate with `check-verdict.sh`, post the final comment (attaching visuals), open any follow-up issues, and send the human the `<= 5`-line Decision Relay below.
   - On `[STOP-THE-LINE]`: align with the human, update the issue to the current plan, and re-confirm before resuming.

## Templates

### 1. Coordinator -> Worker (Dispatch Brief)

```text
Read <abs-path-to-coordinate-skill>/references/worker.md before anything else.
Playbook: issue-delivery | Role: <ship-issue | verify-pr>
Target: <owner/repo>#<issue> (PR #<pr> when verify-pr)
Base / Worktree: <base branch> | <existing worktree path or "create via start-task.sh">
Overrides: <narrowed verification scope, extra runtime scenarios, or None.>
```

### 2. Owner -> Coordinator (Delivery Receipt)

```text
Status: READY-FOR-PR | READY-FOR-REVERIFY | BLOCKED
Branch / Head SHA: issue-<N> (`<40-char-head-sha>`)
Summary of Changes: <modules/interfaces changed and capability or fix implemented>
Checks Run: <static/test/runtime gates run and pass status; detail only failures or narrowed scope>
Risks / Not Proven: <anomalies, pre-existing repo issues, uncovered paths, or None.>
```

### 3. Verifier -> Coordinator (Verification Receipt)

```text
Verdict: [VERDICT: PASS|PASS+NOTES|FAIL]
Head SHA / Patch ID: `<40-char-head-sha>` | `<40-char-patch-id>` (rebase_of: `<sha>` if carry-forward)
Gates: <PASS | static/tests FAIL (<reason>) | runtime BLOCKED (<reason>)>
Execution: <independent | rebase-carry-forward | not-applicable (<reason>) | blocked (<reason>)>
Scope & Architecture Audit: <files/modules vs issue boundaries, ratchets, and PR Summary alignment>
Detailed Runtime Evidence: <per-scenario/entity breakdown, exact counts, metrics, offline scans>
Visuals: <local paths to rendered images/videos to attach, or N/A — <reason>>
Not Covered (Gaps): <untested scenarios, environments, or edge cases; or None.>
Findings: <None. | Blocking: `<path:line>` — ... | Non-blocking: `<path:line>` — ... (suggested follow-up)>
Human Decision: <Ready to merge | specific choice or extra runtime scenario>
```

### 4. Worker -> Coordinator (`[STOP-THE-LINE]` Escalation)

```text
[STOP-THE-LINE]
Blocked: <affected task(s) or verification step>
Evidence: <observed fact, failing invariant, or upstream change>
Options: <1) ... | 2) ...>
Need: <human/Coordinator decision required before resuming>
```

### 5. Coordinator -> Human (Decision Relay, <= 5 lines)

```text
Verdict: [VERDICT: PASS|PASS+NOTES|FAIL] — <PR URL>
Runtime Evidence: <1-line scenario count & outcome + visual note if any>
Not Covered (Gaps): <gaps or None.>
Findings: <blocking/non-blocking summary or None.>
Human Decision: <Ready to merge | specific choice or extra scenario>
```
