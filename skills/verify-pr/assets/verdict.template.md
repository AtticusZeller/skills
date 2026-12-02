[VERDICT: PASS|PASS+NOTES|FAIL]
- head_sha: `<40-char-head-sha>`
- patch_id: `<40-char-stable-patch-id>`
- rebase_of: `<prior-verified-head-sha>` (delete unless rebase carry-forward)

### Checks Run

- (L2) `<command>` — <pass/fail and verified behavior>
- (L3) `<runtime smoke or repo verification command>` — <pass/fail, observed output, or skipped reason>

### Findings / Follow-ups

- `None.` (for `PASS`; delete the lines below when passing)
- Blocking (`FAIL` only): `<path:line>` — <input/state -> wrong result, failing command, or violated issue line>; Evidence: `<command + observed output or trace>`
- Non-blocking (`PASS+NOTES`): `<path:line>` — <note> (follow-up: `#<issue>`)

### Remaining Human L5 Acceptance

- <Item from issue or PR Acceptance section, or `None.`>
