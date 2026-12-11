# Issue Delivery Handoff Templates

Markdown message templates used by [playbooks/issue-delivery.md](../playbooks/issue-delivery.md).

## 1. Coordinator -> Worker (Dispatch Brief)

```markdown
Read <abs-path-to-coordinate-skill>/references/worker.md before anything else.
- Playbook: issue-delivery
- Role: <ship-issue | verify-pr>
- Target: <owner/repo>#<issue> (PR #<pr> when verify-pr)
- Base / Worktree: <base branch> | <existing worktree path or "create via start-task.sh">
- Overrides: <task-specific constraints, if any; for verify-pr, include both scopes below for use if §1 requires a full §2 audit>
  - Audit existing Owner runs: <exact head_sha matching headRefOid; covered scenarios → local raw artifact paths, or None.>
  - Run independently: <uncovered checks, adversarial/negative probes, unseen held-out tasks; affected scenarios requiring re-run and why>
```

## 2. Owner -> Coordinator (Delivery Receipt)

```markdown
- Status: READY-FOR-PR | READY-FOR-REVERIFY | BLOCKED
- Branch / Head SHA: issue-<N> (`<40-char-head-sha>`)
- Summary of Changes: <modules/interfaces changed and capability or fix implemented>
- Checks Run: <static/test/runtime gates run and pass status; detail only failures or narrowed scope>
- Expensive/scarce runtime evidence: <None if not run; otherwise repeat the fields below per run>
  - head_sha: `<40-char SHA actually exercised>`
  - Covered scenarios: <scenario IDs and seeds/configurations exercised>
  - Local raw artifact paths: <map scenarios to metrics, logs, doctor output, and keyframes as applicable>
- Risks / Not Proven: <anomalies, pre-existing repo issues, uncovered paths, or None.>
```

## 3. Verifier -> Coordinator (Verification Receipt)

```markdown
- Verdict: [VERDICT: PASS|PASS+NOTES|FAIL]
- Head SHA / Patch ID: `<40-char-head-sha>` | `<40-char-patch-id>` (rebase_of: `<sha>` if carry-forward)
- Gates: <CI green (not re-run) | local fallback PASS | static/tests FAIL (<reason>) | runtime BLOCKED (<reason>)>
- Execution: <independent | rebase-carry-forward | not-applicable (<reason>) | blocked (<reason>)>
- Layered Audit (Arch / Tests / Rules / Summary): <architecture & abstractions, test rigor, issue contract & repo soft rules, and PR Summary accuracy>
- Audited same-SHA Owner artifacts: <scenarios → local raw paths, invariants checked, and audit outcome; or None.>
- Verifier's independent runs: <incremental/held-out scenarios, adversarial probes or required re-runs and why; counts, metrics, raw paths, minimal repro if failed; or reason not run>
- Visuals: <local paths to screenshots/keyframes/overlays mapped to each runtime finding and scenario (required for every visual/GUI/sim/rendered finding under FAIL or PASS+NOTES), or N/A — <reason> for purely non-visual CLI/text surfaces>
- Not Covered (Gaps): <untested scenarios, environments, or edge cases; or None.>
- Findings: <None. | Blocking: `<path:line>` — ... (visual: `<local-image-path>` | `N/A — <reason>`) | Non-blocking: `<path:line>` — ... (visual: `<local-image-path>` | `N/A — <reason>`, suggested follow-up)>
- Human Decision: <Ready to merge | specific choice or extra runtime scenario>
```

## 4. Worker -> Coordinator (`[STOP-THE-LINE]` Escalation)

```markdown
[STOP-THE-LINE]
- Blocked: <affected task(s) or verification step>
- Evidence: <observed fact, failing invariant, or upstream change>
- Options: <1) ... | 2) ...>
- Need: <human/Coordinator decision required before resuming>
```

## 5. Coordinator -> Human (Decision Relay, <= 5 lines)

```markdown
- Verdict: [VERDICT: PASS|PASS+NOTES|FAIL] — <PR URL>
- Runtime Evidence: <1-line scenario count & outcome + clickable visual link(s) (`[label](<url-or-path>)`) or `N/A — <reason>`>
- Not Covered (Gaps): <gaps or None.>
- Findings: <blocking/non-blocking summary with clickable visual link (`[label](<url-or-path>)`) per visual/runtime finding, or None.>
- Human Decision: <Ready to merge | specific choice or extra scenario>
```
