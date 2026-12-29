# Refactoring Handoff Templates

Markdown message templates used by [playbooks/refactoring.md](../playbooks/refactoring.md).

On kickoff or `--reply`, `handoff.py` attaches the worker contract, the playbook and any applicable `Reply` command. It recursively attaches skills declared by `metadata.requires` and applicable `metadata.requires-<role>` keys. Missing or invalid dependencies stop dispatch before output or send. Verifiers also receive the `verify-pr` skill and the full lens reference. Specialists load their assigned section and dependencies separately with `context.py load --role <role>`.

`dispatch --resume` renders the same delta as sending to an existing dispatch. Delivery and verification receipts with `--since <prior-head-sha>` omit unchanged details. Earlier evidence keeps its original revision.

## 1. Coordinator -> Worker (Dispatch Brief)

```markdown
<Kickoff or continuation instruction from handoff.py>
- Playbook: refactoring
- Role: <scout | owner | verifier>
- Target: <owner/repo>#<issue> (add PR #<pr> for review)
- Base / Worktree: <base branch> | <existing worktree path or "create via start-task.sh">
- Evidence: <relevant results, artifact pointers and gaps, if supplied>
- Pinned Contract & Target Shape: <observable behavior to preserve; target modules/types/call graph>
- Out of Scope / Overrides: <explicit non-goals, split-out items, extra equivalence checks, or None.>
```

## 2. Owner -> Coordinator (Refactoring Receipt)

```markdown
- Status: READY-FOR-PR | READY-FOR-REVERIFY | BLOCKED
- Branch / Head SHA: <branch> (`<40-char-head-sha>`)
- Structure Changed: <modules, types, boundaries, and commit slices (subtraction -> reshape -> cleanup)>
- Changes since: <40-char-prior-head-sha> (present only with `--since`)
- Behavior Pin: <characterization tests, snapshots, or harness added before moving structure; omitted if unchanged with `--since`>
- Legacy APIs Deleted: <migrated callers and deleted symbols/shims, including non-code spot-check; omitted if unchanged with `--since`>
- Equivalence Proof: <real-artifact output diff, baseline replay, or runtime smoke with observed outcome>
- Reader-Load Delta: <concrete reduction in indirection layers or hidden mutable state>
- Checks Run: <new and audited checks with evidence pointers; note any deferred gates>
- Reverted / Split Out: <speculative cleanups reverted or uncovered bugs/features split out, or None.>
- Risks / Not Proven: <uncovered paths, pre-existing repo issues, or None.>
```

## 3. Verifier -> Coordinator (Refactoring Verification Receipt)

```markdown
- Verdict: [VERDICT: PASS|PASS+NOTES|FAIL]
- Head SHA / Patch ID: `<40-char-head-sha>` | `<40-char-patch-id>` (rebase_of: `<sha>` if carry-forward)
- Gates: <PASS | static/tests FAIL (<reason>) | runtime BLOCKED (<reason>)>
- Execution: <independent | rebase-carry-forward | not-applicable (<reason>) | blocked (<reason>)>
- Pin & Equivalence Audit: <behavior pinned; Verifier's own equivalence command, result and artifact, or blocker>
- Changes since: <40-char-prior-head-sha> (present only with `--since`)
- Legacy Cleanup & Scope Audit: <old APIs/shims/string refs removed; zero unrequested behavior changes; omitted if unchanged with `--since`>
- Visuals: <local paths to rendered artifacts to attach, or N/A — <reason>; omitted if unchanged with `--since`>
- Reader-Load Verdict: <IMPROVED (<why>) | NOT IMPROVED (Blocking: <why>)>
- Not Covered (Gaps): <untested realistic scenarios or environments; or None.>
- Findings: <None. | Blocking: `<path:line>` — ... | Non-blocking: `<path:line>` — ... (suggested follow-up)>
- Human Decision: <Ready to merge | specific choice or extra check>
```

## 4. Worker -> Coordinator (`[STOP-THE-LINE]` Escalation)

```markdown
[STOP-THE-LINE]
- Blocked: <affected refactor slice or verification step>
- Evidence: <observed fact, uncovered bug/requirement, or broken contract>
- Options: <1) split out and proceed on pinned contract | 2) re-route to feature/bugfix>
- Need: <human/Coordinator decision required before resuming>
```

## 5. Coordinator -> Human (Refactoring Decision Relay, <= 5 lines)

```markdown
- Verdict: [VERDICT: PASS|PASS+NOTES|FAIL] — <PR URL>
- Structure & Pin: <structural change shipped; behavior pin held>
- Equivalence & Reader Load: <real-artifact proof; concrete reader-load delta>
- Kept / Reverted & Findings: <what shipped vs reverted/split; findings or None.>
- Human Decision: <Ready to merge | specific choice or extra check>
```
