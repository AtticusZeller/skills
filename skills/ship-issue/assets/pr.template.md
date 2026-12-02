Closes #<issue>

## Summary

<What changed and key design choices; link issue tasks instead of restating the plan.>

## Verification

Head SHA: `<40-char-head-sha>`

- (L1) <Structural/boundary check and observed result>
- (L2) `<command>` — <verified behavior and pass summary>
- (L3) `<runtime smoke or repo verification command>` — <verified behavior, observed output, and pass criterion>
- (L4) <Doc or rule check if applicable; if `repo-docs` is enabled, synced allowlisted docs and check output>

```text
$ <command>
<observed output; note explicitly if trimmed>
```

Not proven by automated checks: <fakes, skipped paths, or environments not exercised.>

## Attention

<Optional: riskiest hunks, invariants, or trade-offs for Verifier. When `show-me-your-work` is enabled, add a `## Decisions` table from local `decisions.tsv` and lead `## Attention` with `reviewed by <model>`. Delete when empty.>

## Acceptance (L5)

Worktree: `~/worktrees/<repo>/issue-<N>`

1. `<command>` — passes when <observable criterion>.

## Open items

- <Out-of-scope follow-up issue link. Delete when empty.>
