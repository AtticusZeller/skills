[VERDICT: PASS|PASS+NOTES|FAIL]
- head_sha: `<40-char-head-sha>`
- patch_id: `<40-char-stable-patch-id>`
- rebase_of: `<prior-verified-head-sha>` (delete unless rebase carry-forward)
- gates: `<PASS | static/tests FAIL (<reason>) | runtime BLOCKED (<reason>)>`

### What Shipped

- <1–3 lines checking change surface and architectural alignment against the confirmed issue.>

### Runtime Evidence

- Execution: <independent | rebase-carry-forward | not-applicable (<reason>) | blocked (<reason>)>
- Tested: <scenarios, seeds/inputs, and key observed metrics; or N/A — <reason>>
- Not Covered (Gaps): <untested scenarios, environments, or edge cases; or None.>
- Visuals: <inline rendered images, plots, or videos; or N/A — <reason>>

### Findings / Follow-ups

- `None.` (for `PASS`; delete the lines below when passing)
- Blocking (`FAIL` only): `<path:line>` — <wrong behavior, failing check, or violated issue line>
- Non-blocking (`PASS+NOTES`): `<path:line>` — <note> (follow-up: `#<issue>`)

### Human Decision

- <Ready to merge | Specific decision or additional runtime scenario needed from human>
