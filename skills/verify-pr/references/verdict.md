# Verifier Checklist & Verdict Format

`plan-issue/scripts/issue-status.sh` parses the latest Verifier verdict from PR comments (or
non-pending PR reviews) to decide whether `next_role` is `owner` or `human-merge`. Keep the header
and metadata lines exact.

## Verification Checklist

1. **Independence & entry state:** confirm you are not the PR author/owner, the issue is
   `[CONFIRMED]` without an open `[STOP-THE-LINE]`, the PR is open and not draft, and CI is green
   or absent.
2. **Patch identity:** run `scripts/patch-id.sh --repo <path> --base <remote>/<base> --head <sha>`.
   If comparing against a prior `PASS` / `PASS+NOTES` verdict returns exit `0` and CI is green,
   carry forward with the rebase format below.
3. **Contract coverage & scope:** check every `Change`, `Verification` (`L1`–`L5`), and `Done`
   item against the diff. Flag unrequested changes or missing items.
4. **Code & docs audit:** read changed files in full (not only diff hunks), scrutinize the PR's
   `Attention` items, verify module ownership, and confirm allowlisted `repo-docs` match the final
   code.
5. **Independent execution on `headRefOid`:** run the repository's `AGENTS.md` L2 gates (tests,
   lint, format, types, docs check) and L3 real runtime verification (`verify-<repo>` or smoke run)
   yourself.
6. **Evidence discipline:** post a `FAIL` finding only when backed by a failing command/test, a
   concrete input/state → wrong result trace, or an exact line of the confirmed issue the diff
   violates. Never block merge on style preferences or out-of-scope improvements; record those
   under `PASS+NOTES` and file follow-up issues.

## Machine-Readable Parser Contract

`plan-issue/scripts/issue-status.sh` reads:

- **First non-empty line:** `[VERDICT: PASS]`, `[VERDICT: PASS+NOTES]`, or `[VERDICT: FAIL]`.
- **Metadata lines (inside the same comment):**
  - `- head_sha: \`<40-char-head-sha>\``
  - `- patch_id: \`<40-char-stable-patch-id>\``

Post with:

```bash
gh pr comment <pr> -R <owner/repo> --body-file <file>
```

Never use `gh pr review --approve`; merge approval belongs to the human.

## Templates

### PASS or PASS+NOTES

```markdown
[VERDICT: PASS]
- head_sha: `<40-char-head-sha>`
- patch_id: `<40-char-stable-patch-id>`

### Checks Run
- (L2) `<command>` — passed
- (L3) `<verify-repo or smoke command>` — passed (<key observed output>)

### Remaining Human L5 Acceptance
- <Item from issue / PR Acceptance section, or "None.">
```

For `PASS+NOTES`, change the first line to `[VERDICT: PASS+NOTES]` and add:

```markdown
### Non-blocking Notes & Follow-ups
- `<path:line>` — <note> (follow-up: #<issue-number>)
```

### Rebase Carry-Forward (patch-id match)

```markdown
[VERDICT: PASS]
- head_sha: `<new-40-char-head-sha>`
- patch_id: `<matching-40-char-patch-id>`
- rebase_of: `<prior-verified-head-sha>`

Patch identity matches the previously verified head (`patch-id.sh --compare` exited 0) and CI on
the rebased head is green.
```

### FAIL

```markdown
[VERDICT: FAIL]
- head_sha: `<40-char-head-sha>`
- patch_id: `<40-char-stable-patch-id>`

### Blocking Findings
1. `<path:line>` — <failure scenario: input or state -> wrong result, or contradicted issue contract>
   - Evidence: `<command + observed failing output, or concrete trace>`

### Checks Run
- (L2) `<command>` — <pass/fail>
- (L3) `<command>` — <pass/fail or skipped because L2 failed>
```
