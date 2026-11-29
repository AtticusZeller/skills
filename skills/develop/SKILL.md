---
name: develop
description: Issue-driven development of a feature or bug fix in any GitHub repository. The plan lives in a GitHub issue the human confirms, the work happens in its own worktree, and the code reaches the base branch through a pull request after review and the human's acceptance. Defined by roles (coordinator, implementer, reviewer, human) with GitHub hand-off artifacts, so one agent can play every role in turn or a coordinator can hand roles to separate workers. Use to start, resume, review, or close out such work.
disable-model-invocation: true
---

# Develop

The issue is the contract. Code, review, verification and the pull request all trace back to it,
and nothing gets built that it does not cover. Every hand-off lives on GitHub, because a new
worktree cannot see another branch's local files while an issue is visible to every agent: anyone
given the issue number can read the current state and continue from there.

Most of the effort lands before any code is written. Time spent making the issue precise is the
implementation, decided in a form the human can still change cheaply.

## Authorization

Invoking this skill authorizes the actions written here: creating branches and worktrees, pushing
the work branch, opening a draft pull request, commenting on the issue and pull request, and
editing the issue body after the human has confirmed a correction. Merging, pushing to the base
branch, closing issues, and deleting branches need an explicit instruction from the human in this
conversation or on GitHub.

Use only `git` and `gh`. How workers are started is the caller's choice; this skill does not
depend on any multi-agent tool. Write issues, comments and pull request bodies in the language the
human reads.

## Roles

Each role starts when its entry condition holds and ends by leaving its artifact on GitHub. One
agent may play every role in sequence; a coordinator may hand a role to a separate worker by
passing the issue number, the role, and the actions it may take. Do not brief workers with
anything that is not on the issue — if it matters, write it there.

### Coordinator

**Enter** when the human brings a request (feature, bug, rework) or an issue that is not yet
confirmed.

1. Restate the goal in one or two sentences and check it with the human.
2. Read the code. Use `/how` for how something works and `/why` for why it is that way; read the
   source yourself for anything the plan will turn on.
3. Check the architecture before choosing a fix: which module owns this responsibility, and can
   this class of error be stopped by structure first, then types, then lint, then a test — with a
   written rule only as the last resort. A bug fix starts from a reproduction and a root cause with
   evidence, not from the symptom.
4. Settle repository facts yourself; ask the human only for what the evidence cannot decide —
   scope, architecture, interfaces, acceptance.
5. Write or update the issue following `references/issue.md`, and run its readiness checklist.
   The issue lives in the repository whose code changes. If that repository has issues disabled
   (common on forks), enable them with `gh repo edit <owner/repo> --enable-issues` first; if that
   is refused for lack of permission, stop and report. Work that changes several repositories gets
   one issue in each, and each issue links the others.
6. Ask the human to confirm. Confirmation is an explicit statement from the human; silence and
   agent confidence are not. If the human confirms in conversation, record it as an issue comment
   quoting them with the date.

**Artifact**: an issue in the `references/issue.md` format with a confirmation comment from or
quoting the human.

### Implementer

**Enter** when the issue has a confirmation comment and no open correction.

1. Run `scripts/start-task.sh <issue>` from a checkout of the issue's repository (`--repo` when gh
   cannot tell which one). It takes the base from the remote whose URL matches that repository,
   creates (or reuses) the branch and worktree from the issue's workspace block — base branch,
   start commit, branch, worktree path, default `~/worktrees/<repo>/<branch>`, `--dir` for another
   path — and writes the resolved values back into the issue. Rerunning it is safe. It stops
   instead of guessing when no remote matches, when the local branch is behind or diverged from
   `origin`, or when the issue body changed while it ran; resolve the reported state yourself —
   never reset someone's work to make it pass. Work only inside that worktree.
2. Implement the issue's `Change` items. After the first push, open a draft pull request whose body
   follows `references/pr.md` and starts with `Closes #<issue>`.
3. Run the gates in order, and stop at the first failure:
   1. the repository's own tests (Python: `uv run pytest`);
   2. lint and type checks scoped to the changed files (Python: `ruff check`, `ruff format --check`,
      `ty check`, following `modern-python`) — a shared repository reports pre-existing findings
      otherwise, and reformatting files you did not write buries the diff;
   3. a smoke run, or the repository's `verify-<repo>` skill when it has one.
4. Tick an issue `Verification` or `Done` box only after checking that item against the code and
   its evidence. Paste the commands and the observed output into the pull request, under the head
   commit SHA they ran on. Evidence for an older commit does not cover a newer one.
5. Answer review findings: verify each one yourself before acting, fix the confirmed ones, reply to
   each with the commit or the counter-evidence.

**Artifact**: a draft pull request with gate evidence, plus the workspace block in the issue.

### Reviewer

**Enter** when the pull request has evidence for every gate at its current head commit. A
separate worker sees the diff
without the implementer's assumptions and is preferred; the implementer may review its own work
only after re-reading the issue as the specification.

Follow `references/review.md`: the issue body and its comments are the specification, the pull
request diff is the subject, and every finding is verified before it is posted.

**Artifact**: a review on the pull request (`gh pr review --comment`) that names the head SHA it
reviewed and lists verified findings, or states that none were found and what was checked.

### Human

**Enter** at three points: when the issue is ready to confirm, when review is clean and acceptance
is pending, and when the work is accepted.

- Confirm or correct the issue.
- Run acceptance in the worktree with the commands and pass criteria from the pull request's
  acceptance section — real hardware, credentials, or environments the agent cannot reach.
- Give the merge instruction.

**Artifact**: the confirmation comment on the issue, the acceptance result on the pull request
naming the head SHA that was accepted, and the merge.

## Picking up from GitHub

Read the issue and its pull request as JSON. `--comments` alone prints only the comments when the
output is not a terminal, which drops the specification and the evidence:

```bash
gh issue view <n> --json title,body,comments
gh pr view <branch> --json number,body,comments,reviews,headRefOid,isDraft
```

Evidence, reviews and acceptance each apply to the head SHA they name; compare it with
`headRefOid`. Then take the first role whose entry condition holds:

| State on GitHub | Next role |
|---|---|
| no issue, or no confirmation comment | coordinator |
| a correction comment awaiting the human | human |
| confirmed, no pull request | implementer |
| gate evidence missing for the head SHA, or review findings unanswered | implementer |
| gate evidence for the head SHA, no review of it | reviewer |
| review of the head SHA clean, no acceptance result for it | human |
| accepted at the head SHA | implementer closes out, human merges |

## When the issue turns out to be wrong

It will: issues are written before the code is read closely. When an assumption fails, a contract
is undefined, or the base has moved, stop work on the affected items. Comment on the issue with
what you found and the evidence, and the options if there are several. Continue only with work the
finding does not touch. After the human confirms a correction, edit the issue body to match; the
reasoning stays in the comment thread, so a reviewer can see which assumptions were revisited. Do
not patch quietly and mention it later — a change the human never saw is one a reviewer cannot
audit.

## Closing out

After acceptance at the head SHA:

1. Sync repository documentation only where the `repo-docs` skill allows it: knowledge the code and
   git history cannot reproduce. Discussion, plans and corrections stay on the issue and pull
   request; do not write plan or log files into the repository.
2. Commit with `git-commit` and push. If nothing changed, skip to step 4.
3. A closeout commit that touches only documentation does not reopen the code gates or
   acceptance. Rerun the checks that apply to the changed documents (the repository's doc checks,
   link or format checks), paste them under the new head SHA, and have a reviewer look at only
   that documentation diff (`git diff <accepted-sha>..HEAD`). A closeout commit that touches
   anything else is not a closeout: return to the gates, review and acceptance for the new head.
4. Update the pull request body with the final evidence, mark it ready (`gh pr ready`), and wait
   for the human's merge instruction.

## Boundaries worth holding

- Verbatim copies of upstream code stay verbatim. Fix upstream bugs upstream and record them as
  open items; a local patch costs every future `diff`-based sync.
- Formal claims need evidence. Tests against fakes prove the wiring, not the behaviour; say so in
  the pull request rather than letting green tests imply a working system.
- Verification only the human can run goes into the acceptance section with the command and the
  pass criterion. Commands you supplied are not evidence that they passed.
