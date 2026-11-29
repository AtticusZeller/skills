# Reviewing the Pull Request

The issue is the specification and the diff is the subject. A finding that has not been checked
against the code is a guess; a reviewer without the implementer's context often spots the right
symptom and blames the wrong cause, so verification is the reviewer's job before it is posted, and
the implementer's job again before acting on it.

## Inputs

```bash
gh issue view <issue> --json title,body,comments                  # plan and confirmed corrections
gh pr view <pr> --json body,comments,reviews,headRefOid,commits   # evidence and earlier reviews
gh pr diff <pr>
```

Request the fields explicitly: with `--comments` and output that is not a terminal, gh prints only
the comments and drops the issue and pull request bodies. Note `headRefOid`; the review covers that
commit and no later one.

Read the issue first and form your own expectation of the change before reading the diff. When the
worktree is available, read changed files in full there; a diff hides the surrounding code that
decides whether a change is correct.

## What to check

1. **Coverage.** Every `Change` item has code in the diff, and every `Done` item has evidence in
   the pull request or an `(L5)` acceptance step.
2. **Scope.** Every hunk traces to an item or a confirmed correction. Unrelated edits, reformatting
   and speculative features are findings.
3. **Correctness.** Look for inputs or states that produce a wrong result: edge cases, error paths,
   concurrency, resource cleanup, behaviour on rerun.
4. **Ownership and layer.** The change lands in the module the issue named. Each `Done` item's
   evidence comes from the layer the issue named for it, in the prevention table and the
   `Verification` tag. For example, a class the issue stops at L2 needs a check that fails when
   the mistake is reintroduced; a passing smoke run (L3) or a new rule in the docs (L4) does not
   cover it. Evidence from a weaker layer than the issue named is a finding, and so is a mechanism
   built at a weaker layer than the row says.
5. **Evidence.** The pasted output matches the commands, names the head SHA under review, the gates
   ran in order on the changed files, and claims are no stronger than the evidence — tests against
   fakes prove wiring only.
6. **The issue itself.** If the diff is faithful but the plan is wrong, that is a finding for the
   issue, not the code: comment on the issue with the evidence.

Rerun the cheap gates yourself when you can; report what you ran.

## Verifying a finding

Before posting, each finding needs one of: a command or test that shows the failure, a concrete
input and the wrong output it produces, or a line of the issue the diff contradicts. Drop findings
you cannot support, or post them separately as questions.

## Posting

Post one review with every finding, most severe first:

```bash
gh pr review <pr> --comment --body-file <file>
```

Use `--comment`, not `--approve`: approval is the human's call, and GitHub refuses approval from
the pull request's author account. Start the review with the head SHA you reviewed. For each
finding give:

- `path:line`;
- severity: `blocking` (wrong result, broken contract, missing `Done`) or `minor`;
- the failure scenario: input or state → wrong result;
- the evidence you used to verify it.

A clean review says so and lists what was checked, so the next role knows which commit was
reviewed. A later push needs a new review; for a documentation-only closeout commit, review only
`git diff <accepted-sha>..HEAD` (see `SKILL.md`, Closing out).

## The implementer's reply

Answer every finding on the pull request: the fixing commit, or the counter-evidence when the
finding does not hold. A finding that changes the plan goes to the issue as a correction comment
and waits for the human.
