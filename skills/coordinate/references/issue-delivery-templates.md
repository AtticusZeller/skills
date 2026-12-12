# Issue Delivery Handoff Templates

Markdown message templates used by [playbooks/issue-delivery.md](../playbooks/issue-delivery.md).

## 1. Coordinator -> Worker (Dispatch Brief)

```markdown
Read <abs-path-to-coordinate-skill>/references/worker.md before anything else.
- Playbook: issue-delivery
- Role: <ship-issue | verify-pr>
- Target: <owner/repo>#<issue> (PR #<pr> when verify-pr)
- Base / Worktree: <base branch> | <existing worktree path or "create via start-task.sh">
- Overrides: <task-specific constraints, or None; for verify-pr:>
  - Run: <uncovered, adversarial, and held-out probes>
  - Audit: <Owner runtime head_sha and scenario -> artifact paths, or None.>
```

## 2. Owner -> Coordinator (Delivery Receipt)

```markdown
- Status: READY-FOR-PR | READY-FOR-REVERIFY | BLOCKED
- Branch / Head SHA: issue-<N> (`<40-char-head-sha>`)
- Summary of Changes: <modules/interfaces changed and capability or fix>
- Checks Run: <gates run and pass status; detail only failures or narrowing>
- Runtime Evidence: <None, or `head_sha` | scenarios | local raw artifact paths>
- Risks / Not Proven: <anomalies, uncovered paths, or None.>
```

## 3. Verifier -> Coordinator (Verification Receipt)

```markdown
- Verdict: [VERDICT: PASS|PASS+NOTES|FAIL]
- Head SHA / Patch ID: `<40-char-head-sha>` | `<40-char-patch-id>` (rebase_of: `<sha>` if carry-forward)
- Gates: <CI green | local fallback PASS | static/tests FAIL (<reason>) | runtime BLOCKED (<reason>)>
- Execution: <independent | rebase-carry-forward | not-applicable (<reason>) | blocked (<reason>)>
- Layered Audit (Arch / Tests / Rules / Summary): <concise findings per layer>
- Independent runs: <incremental/adversarial/held-out probes or re-runs, metrics, raw paths, minimal repro if failed, or reason not run>
- Audited Owner artifacts: <same-SHA scenarios -> raw paths and invariants checked, or None.>
- Visuals: <local paths mapped to visual findings/scenarios, or `N/A — <reason>`>
- Not Covered (Gaps): <untested scenarios/edges, or None.>
- Findings: <None. | Blocking: `<path:line>` — ... (visual: `<path>` | `N/A — <reason>`) | Non-blocking: `<path:line>` — ... (suggested follow-up)>
- Human Decision: <Ready to merge | specific choice or extra scenario>
```

## 4. Worker -> Coordinator (`[STOP-THE-LINE]` Escalation)

```markdown
[STOP-THE-LINE]
- Blocked: <affected task(s) or verification step>
- Evidence: <observed fact, failing invariant, or upstream change>
- Options: <1) ... | 2) ...>
- Need: <decision required before resuming>
```

## 5. Coordinator -> Human (Decision Relay, <= 5 lines)

```markdown
- Verdict: [VERDICT: PASS|PASS+NOTES|FAIL] — <PR URL>
- Runtime Evidence: <1-line scenario outcome + clickable visual link(s) or `N/A — <reason>`>
- Not Covered (Gaps): <gaps or None.>
- Findings: <blocking/non-blocking summary with clickable visual link per visual finding, or None.>
- Human Decision: <Ready to merge | specific choice or extra scenario>
```
