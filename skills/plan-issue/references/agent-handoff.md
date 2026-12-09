# Agent Handoff Templates

Concise message templates for agent-to-agent handoffs across `plan-issue`, `ship-issue`, and `verify-pr`. Send links instead of restating issue or PR bodies, and omit passing gate logs.

## 1. Coordinator -> Owner / Verifier (Dispatch)

```text
Role: <ship-issue | verify-pr>
Target: <owner/repo>#<issue> (PR #<pr> when verify-pr)
Base / Worktree: <base branch> | <existing worktree path or "create via start-task.sh">
Overrides: <narrowed verification scope, extra runtime scenarios, or None.>
```

## 2. Owner -> Coordinator / Verifier (Completion Card, 3–5 lines)

```text
Status: READY-FOR-VERIFY | READY-FOR-HUMAN | BLOCKED
PR: <PR URL> (Closes #<issue>, head `<short-sha>`)
Gates: repo checks PASS (or exact failing/narrowed scope)
Risks / Gaps: <anomalies, uncovered paths, or None.>
```

## 3. Verifier -> Coordinator / Owner / Human (Verdict Summary, <= 6 lines)

```text
Verdict: [VERDICT: PASS|PASS+NOTES|FAIL] — <PR URL> (head `<short-sha>`)
Gates: <PASS | static/tests FAIL (...) | runtime BLOCKED (...)>
Not Covered (Gaps): <untested scenarios/edges, or None.>
Findings: <blocking/non-blocking summary with follow-up links, or None.>
Human Decision: <Ready to merge | specific human choice or extra runtime scenario>
```

## 4. Owner / Verifier -> Coordinator (`[STOP-THE-LINE]` Escalation)

Post on the GitHub issue starting with `[STOP-THE-LINE]`, then send the comment URL to Coordinator:

```text
[STOP-THE-LINE]
Blocked: <affected task(s) or verification step>
Evidence: <observed fact, failing invariant, or upstream change>
Options: <1) ... | 2) ...>
Need: <human/Coordinator decision required before resuming>
```
