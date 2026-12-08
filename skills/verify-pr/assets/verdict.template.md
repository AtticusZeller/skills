[VERDICT: PASS|PASS+NOTES|FAIL]
- head_sha: `<40-char-head-sha>`
- patch_id: `<40-char-stable-patch-id>`
- rebase_of: `<prior-verified-head-sha>` (delete unless rebase carry-forward)

### Summary (L1–L5)

- **L1:** <one-sentence structural, contract, and boundary verdict>
- **L2:** <one-sentence automated test, lint, and type-check verdict>
- **L3:** <one-sentence independent runtime verification verdict>
- **L4:** <one-sentence diff, scope, and docs audit verdict>
- **L5:** <one-sentence remaining human acceptance summary, or None>

### Runtime L3 Evidence

- Execution: <independent | rebase-carry-forward | not-applicable (<reason>) | blocked (<reason>)>
- Coverage: <representative scenarios/tasks, trial or seed count, randomization or boundary inputs; or N/A — <reason>>
- Metrics: <pass rate and key observed measurements; or N/A — <reason>>
- Visuals: <inline rendered images or videos for visually observable output, or N/A — <reason>>

### Findings / Follow-ups

- `None.` (for `PASS`; delete the lines below when passing)
- Blocking (`FAIL` only): `<path:line>` — <wrong behavior, failing check, or violated issue line>
- Non-blocking (`PASS+NOTES`): `<path:line>` — <note> (follow-up: `#<issue>`)

### Remaining Human L5 Acceptance

- <Item from issue or PR Acceptance section, or `None.`>

<details>
<summary>Coordinator Audit Details</summary>

#### Commands & Exit Codes

- (L1) `<command>` — exit `<exit-code>`: <observed result>
- (L2) `<command>` — exit `<exit-code>`: <observed result>
- (L3) `<command>` — exit `<exit-code>`: <observed result>

#### Code Audit & Evidence Notes

- `<path:line>` — <audit observation, baseline diff note, or raw trace excerpt>

</details>
