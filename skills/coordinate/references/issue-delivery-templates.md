# Issue Delivery Handoff Templates

Markdown message templates rendered by `scripts/handoff.py` and used by [playbooks/issue-delivery.md](../playbooks/issue-delivery.md) (and [playbooks/issue-free.md](../playbooks/issue-free.md) for `verification-receipt`).

On kickoff or `--reply`, `handoff.py` attaches the worker contract and role instructions, plus the applicable `Reply` command. It recursively attaches skills declared by `metadata.requires` and applicable `metadata.requires-<role>` keys. Missing or invalid dependencies stop dispatch before output or send. The `verify-pr` lead receives the full lens reference. Specialists load their assigned section and dependencies separately with `context.py load --role <role>`.

`dispatch --resume` renders the same delta as sending to an existing dispatch. Delivery and verification receipts with `--since <prior-head-sha>` omit unchanged details. Earlier evidence keeps its original revision.

## 1. Coordinator -> Owner (`plan-issue` Dispatch Brief)

```markdown
<Kickoff or continuation instruction from handoff.py>
- Playbook: issue-delivery
- Role: plan-issue
- Target: <owner/repo> (or <owner/repo>#<issue> when re-planning)
- Base / Worktree: <base branch> | <read-only (no implementation worktree yet)>
- Evidence: <relevant results, artifact pointers and gaps, if supplied>
- Goal: <original user goal or observed problem>
- Constraints: <repo/RFC boundaries, non-goals, authorization scope, or None.>
- Overrides: <task-specific constraints, or None.>
```

## 2. Owner -> Coordinator (`plan-receipt`)

```markdown
- Recommendation: OPEN-ISSUE | NO-ISSUE | NEED-DECISION
- Verified Facts: <confirmed root cause, repro evidence, or disproved assumptions>
- Unknowns / Gaps: <unverified items, or None.>
- Options & Trade-offs: <candidate approaches including simpler alternatives and why one is recommended>
- Acceptance Criteria: <criteria, reference to the draft’s Verification section, or N/A>
- Open Decisions: <choices requiring Coordinator/human alignment, or None.>
- Issue Draft: <template-ready draft body, or N/A>
```

## 3. Coordinator -> Owner (`ship-issue` Dispatch Brief / Resume)

```markdown
<Kickoff or continuation instruction from handoff.py>
- Playbook: issue-delivery
- Role: ship-issue
- Target: <owner/repo>#<issue>
- Base / Worktree: <base branch> | <existing worktree path or "create via start-task.sh">
- Evidence: <relevant results, artifact pointers and gaps, if supplied>
- Scope Deltas: <changes to the authorized scope since the plan receipt, or None.>
- Overrides: <task-specific constraints, or None.>
```

## 4. Owner -> Coordinator (`delivery-receipt`)

```markdown
- Status: READY-FOR-PR | READY-FOR-REVERIFY | BLOCKED
- Branch / Head SHA: issue-<N> (`<40-char-head-sha>`)
- Summary of Changes: <modules/interfaces changed and capability or fix>
- Checks Run: <new and audited checks with evidence pointers; note any deferred gates>
- Changes since: <40-char-prior-head-sha> (present only with `--since`)
- Runtime Evidence: <None, See Checks Run (`--runtime-in-checks`), or `head_sha` | scenarios | local raw artifact paths; omitted if unchanged with `--since`>
- Risks / Not Proven: <anomalies, uncovered paths, or None.>
```

## 5. Coordinator -> Verifier (`verify-pr` Dispatch Brief)

```markdown
<Kickoff or continuation instruction from handoff.py>
- Playbook: issue-delivery
- Role: verify-pr
- Target: <owner/repo>#<issue>[, #<issue>...] (PR #<pr>)
- Base / Worktree: <base branch> | <existing worktree path>
- Evidence: <relevant results, artifact pointers and gaps, if supplied>
- Overrides: <task-specific constraints, or empty>
  - Run Clues: <optional hints; defaults to Verifier deciding independently>
  - Audit: <Owner runtime head_sha and scenario -> artifact paths, or None.>
```

## 6. Verifier -> Coordinator (`verification-receipt`)

```markdown
- Verdict: [VERDICT: PASS|PASS+NOTES|FAIL]
- Head SHA / Patch ID: `<40-char-head-sha>` | `<40-char-patch-id>` (rebase_of: `<sha>` if carry-forward)
- Gates: <executed, credited or pending checks with source and revision; failed or blocked checks with evidence>
- Execution: <independent | rebase-carry-forward | not-applicable (<reason>) | blocked (<reason>)>
- Acceptance Criteria: all-met | unmet-fix | unmet-needs-human
- Changes since: <40-char-prior-head-sha> (present only with `--since`)
- Layered Audit (Arch / Tests / Rules / Summary): <concise findings per layer; omitted if unchanged with `--since`>
- Audited Owner artifacts: <same-SHA scenarios -> raw paths and invariants checked, or None.; omitted if unchanged with `--since`>
- Visuals: <local paths mapped to visual findings/scenarios, or `N/A — <reason>`; omitted if unchanged with `--since`>
- Independent runs: <realistic default-environment checks or re-runs, metrics, raw paths, or reason not run>
- Not Covered (Gaps): <untested realistic scenarios or environments, or None.>
- Findings: <None. | Blocking: `<path:line>` — contract conflict or failing command, inputs, expected vs actual and raw artifact (visual: `<path>` | `N/A — <reason>`) | Non-blocking: `<path:line>` — ... (suggested follow-up)>
- Human Decision: <Ready to merge | specific choice or extra scenario>
```

## 7. Worker -> Coordinator (`[STOP-THE-LINE]` Escalation)

```markdown
[STOP-THE-LINE]
- Blocked: <affected task(s) or verification step>
- Evidence: <observed fact, failing invariant, or upstream change>
- Options: <1) ... | 2) ...>
- Need: <decision required before resuming>
```

## 8. Coordinator -> Human (Decision Relay, <= 5 lines)

```markdown
- Verdict: [VERDICT: PASS|PASS+NOTES|FAIL] — <PR URL>
- Runtime Evidence: <1-line scenario outcome + clickable visual link(s) or `N/A — <reason>`>
- Not Covered (Gaps): <gaps or None.>
- Findings: <blocking/non-blocking summary with clickable visual link per visual finding, or None.>
- Human Decision: <Ready to merge | specific choice or extra scenario>
```
