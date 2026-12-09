[VERDICT: PASS|PASS+NOTES|FAIL]
- head_sha: `<40-char-head-sha>`
- patch_id: `<40-char-stable-patch-id>`
- rebase_of: `<prior-verified-head-sha>` (delete unless rebase carry-forward)
- gates: `<PASS | static/tests FAIL (<reason>) | runtime BLOCKED (<reason>)>`

### Runtime Evidence

- Execution: <independent | rebase-carry-forward | not-applicable (<reason>) | blocked (<reason>)>
- Tested: <high-level scenario count, coverage categories, and key metrics only; or N/A — <reason>>
- Not Covered (Gaps): <untested scenarios, environments, or edge cases; or None.>
- Visuals: <inline rendered images, plots, or videos; or N/A — <reason>>

### Findings / Follow-ups

- `None.` (for `PASS`; delete the lines below when passing)
- Blocking (`FAIL` only): `<path:line>` — <wrong behavior, failing check, boundary leak, or mismatch with PR summary>
- Non-blocking (`PASS+NOTES`): `<path:line>` — <note> (follow-up: `#<issue>`)

### Human Decision

- <Ready to merge | Specific decision or additional runtime scenario needed from human>
