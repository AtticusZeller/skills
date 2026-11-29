# The Pull Request

The pull request carries the evidence; the issue carries the plan and its reasoning. A reader
should be able to judge the change from the issue and the pull request alone, without the branch
or the session that produced it.

Open it as a draft after the first push, keep the body current as gates run, and mark it ready only
after acceptance (see `SKILL.md`, Closing out).

```bash
gh pr create --draft --base <base> --head <branch> --title "<conventional title>" --body-file <file>
gh pr edit <n> --body-file <file>
```

## Body

Write in the language the human reads; paste commands and output verbatim.

~~~markdown
Closes #<issue>

## Summary

<Two to five sentences: what changed and the one or two decisions a reviewer needs to know. Link
to the issue sections instead of restating them.>

## Deviations from the issue

- <Each place the code differs from the confirmed issue, with a link to the issue comment where the
  human confirmed the correction. Write "None." when there are none.>

## Verification

Head: `<sha the commands ran on>`

<For each gate in order — tests, lint and type checks on changed files, smoke or verify-<repo> —
the exact command and the observed result. Trim long output to the lines that show pass or fail,
and say what was trimmed.>

```text
$ <command>
<observed output>
```

<State what the evidence does not prove: fakes, skipped cases, environments not exercised.>

## Acceptance

Worktree: `<path from the issue's workspace block>`

1. `<command>` — passes when <observable criterion>.

## Open items

- <Anything left for a follow-up issue, with its link. Delete the section when empty.>
~~~

## Rules

- The first line is `Closes #<issue>` so the merge closes the issue.
- Every `Verification` item in the issue maps to a command here or to an `Acceptance` step.
- A gate that was not run is listed as not run, with the reason. Never describe untested code as
  working.
- Acceptance commands are what the human will run; they are not evidence until the human posts the
  result, naming the head SHA that was accepted.
- Evidence, review and acceptance belong to the head SHA they name. After a new push, update the
  `Head:` line only once the gates have rerun on it.
