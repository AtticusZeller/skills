# Pull Request Contract

The issue holds the plan; the pull request holds the verified evidence and review guidance. A
Verifier or human should be able to judge the change from the issue, the pull request body, and the
diff without reading your session transcript.

## Commands

```bash
gh pr create --draft -R <owner/repo> --base <base> --head issue-<N> --title "<conventional title>" --body-file <file>
gh pr edit <pr> -R <owner/repo> --body-file <file>
gh pr ready <pr> -R <owner/repo>
```

## Body Template

Write prose in the language the human reads; paste commands and observed output verbatim.

~~~markdown
Closes #<issue>

## Summary

<Two to five sentences: what changed and the key design decisions. Link issue sections instead of
restating the plan.>

## Verification

Head SHA: `<40-char-head-sha>`

- (L1) <Structural check and observation>
- (L2) `<command>` — <pass/fail summary>
- (L3) `<verify-repo or smoke command>` — <observed output and pass criterion>
- (L4) <Doc or rule check if applicable>
- Allowlisted `repo-docs` sync (final commit before code-ready): `<files updated + check result, or None.>`

```text
$ <command>
<observed output; note explicitly if trimmed>
```

Not proven by automated checks: <fakes, skipped cases, or environments not exercised.>

## Decisions

| Phase | Decision | Why | Evidence | Result |
|---|---|---|---|---|
| <phase from decisions.tsv> | <decision> | <why> | <pointer> | <outcome> |

## Attention

reviewed by `<model>`

- `<row ts or path:lines>`: <risky invariant, weak evidence, subtle edge case, or trade-off for Verifier and human; or `No flags`>

## Acceptance (L5)

Worktree: `~/worktrees/<repo>/issue-<N>`

1. `<command>` — passes when <observable criterion>.

## Open items

- <Out-of-scope follow-up issue link. Delete section when empty.>
~~~

## Rules

- **First line `Closes #<issue>`.** Merging the PR closes the linked issue automatically.
- **One head SHA for code and docs.** Sync allowlisted `repo-docs` as the final commit before
  marking the PR ready; do not plan a post-acceptance closeout commit.
- **Layer-matched evidence.** Map every `Verification` item in the issue to a command here (L1–L4)
  or to `## Acceptance (L5)`. Never describe untested or mocked behavior as proven end-to-end.
- **Refresh after every push.** Evidence applies only to the `Head SHA:` it names. After pushing
  fixes or rebasing, rerun affected gates and update `Head SHA:` before requesting re-verification.
- **Keep `decisions.tsv` local.** Store it at `$(git rev-parse --git-dir)/decisions.tsv`; distil
  only the signal into `## Decisions` and `## Attention` (leading with `reviewed by <model>`) per
  `show-me-your-work`.
- **L5 is not evidence until the human runs it.** Listing acceptance commands hands them to the
  human; do not mark L5 items complete yourself.
