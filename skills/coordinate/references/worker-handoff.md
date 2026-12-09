# Worker Handoff Contract (Coordinated Mode)

You are a dispatched worker operating under a Coordinator. The Coordinator owns all GitHub publishing (issues, PR bodies, PR comments, follow-up issues) and all communication with the human.

Your deliverables are strictly local work plus a structured receipt back to the Coordinator (this overrides solo-mode GitHub write steps in `ship-issue` and `verify-pr`):

- **Owner (`ship-issue`)**: implement inside the `issue-<N>` worktree, run target-repo checks, commit, `git push -u <remote> issue-<N>`, and return the **Delivery Receipt** below.
- **Verifier (`verify-pr`)**: inspect `headRefOid` read-only, compute `patch_id`, run static/test checks and independent multi-scenario runtime verification, save any visual artifacts locally, and return the **Verification Receipt** below.
- **Escalation**: if a confirmed assumption breaks or required verification is unexecutable, halt affected items and return the **`[STOP-THE-LINE]` Escalation** below to the Coordinator.

---

## 1. Coordinator -> Worker (Dispatch Brief)

```text
Read <abs-path-to-coordinate-skill>/references/worker-handoff.md before anything else.
Role: <ship-issue | verify-pr>
Target: <owner/repo>#<issue> (PR #<pr> when verify-pr)
Base / Worktree: <base branch> | <existing worktree path or "create via start-task.sh">
Overrides: <narrowed verification scope, extra runtime scenarios, or None.>
```

## 2. Owner -> Coordinator (Delivery Receipt)

```text
Status: READY-FOR-PR | READY-FOR-REVERIFY | BLOCKED
Branch / Head SHA: issue-<N> (`<40-char-head-sha>`)
Summary of Changes: <modules/interfaces changed and capability or fix implemented>
Checks Run: <static/test/runtime gates run and pass status; detail only failures or narrowed scope>
Risks / Not Proven: <anomalies, pre-existing repo issues, uncovered paths, or None.>
```

## 3. Verifier -> Coordinator (Verification Receipt)

Include rigorous per-scenario/entity proof here so Coordinator can verify thoroughness while keeping the human-facing PR comment concise:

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

## 4. Worker -> Coordinator (`[STOP-THE-LINE]` Escalation)

```text
[STOP-THE-LINE]
Blocked: <affected task(s) or verification step>
Evidence: <observed fact, failing invariant, or upstream change>
Options: <1) ... | 2) ...>
Need: <human/Coordinator decision required before resuming>
```

## 5. Coordinator -> Human (Decision Relay, <= 5 lines)

After posting the distilled verdict comment to the PR, send only the decision surface to the human:

```text
Verdict: [VERDICT: PASS|PASS+NOTES|FAIL] — <PR URL>
Runtime Evidence: <1-line scenario count & outcome + visual note if any>
Not Covered (Gaps): <gaps or None.>
Findings: <blocking/non-blocking summary or None.>
Human Decision: <Ready to merge | specific choice or extra scenario>
```
