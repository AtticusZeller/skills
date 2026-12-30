---
name: ship-issue
description: Implement authorized work with or without a GitHub Issue, verify the final change and deliver a PR or local result. Use for /ship-issue or implementation delivery.
disable-model-invocation: true
metadata:
  requires: principle-minimize-reader-load
---

# Ship Issue

Implement the authorized change on a topic branch. Deliver a ready PR when authorized, or return the verified local result. Under `/coordinate`, return the assigned delivery result to the Coordinator. Merge only with explicit authorization.

## 1. Establish the delivery contract

- For Issue delivery, use the governing Issue's scope and Verification criteria within the authorized request. Require an open, non-RFC Issue with no unresolved `[STOP-THE-LINE]`.
- For issue-free delivery, use the user's authorized scope and acceptance criteria directly. Do not create an Issue.

Default to issue-free delivery when no governing Issue is specified. Resolve missing or conflicting criteria before implementation. An omitted reference cannot waive a governing Issue.

## 2. Prepare the checkout

Use a concise English topic branch (`<type>/<feature-slug>`), appending `-<N>` for Issue delivery. Run `start-task.sh` once to create or verify the dedicated checkout. Pass `--dir` for an assigned worktree. Reuse matching verification evidence from the Coordinator when available.

```bash
bash <this-skill>/scripts/start-task.sh [<issue>] --branch <topic> [--repo owner/repo] [--dir path] [--base branch]
```

Work strictly inside the selected checkout. For fixes, refresh state and reuse the same branch and worktree.

## 3. Implement and escalate broken assumptions

- Implement the authorized scope in the owning modules and cover realistic behavior.
- If an assumption fails, a contract is undefined, or base changes invalidate the plan, halt affected items and escalate with `[STOP-THE-LINE]` (blocked items, observed evidence, options).
- Before final verification, simplify only the changes you authored where it clearly reduces reader load (`/principle-minimize-reader-load`). Preserve behavior exactly.

## 4. Verify the final tree

Cover the agreed acceptance criteria and applicable `AGENTS.md` gates in order. Credit matching results, run only gaps and required independent checks, and stop at the first failure.

Keep raw results with the command or scenario, revision, environment and outcome. Bind runtime artifacts to a clean `head_sha`.

Optional repo hooks (skip if absent): `repo-docs` (sync allowlisted docs and check in the final commit); `show-me-your-work` (keep `decisions.tsv` local and distill decisions and attention into the PR).

## 5. Deliver and answer verification

- **Local delivery**: return the changes, checks, artifacts and gaps.
- **PR delivery**: push the topic branch and open or update a ready PR. Use `start-task.sh --template` and validate with `start-task.sh --check <pr-body-file>`. Link governing Issues with `Closes`; for issue-free work, omit `Closes` and state the agreed scope and acceptance criteria.
- **PR evidence**: summarize passing gates as `Repo checks: PASS`. Put failures, deviations and narrowing under `## Risks / Not Proven`. Refresh `Head SHA` after every push, rebase when required and follow CI to green.
- **Review findings**: use a verified failure on current inputs as the pre-fix reproduction. Fix the cause, add regression coverage and check affected paths once on the fixed version. Return the delta, head and evidence. Dispute unsupported findings with evidence; escalate contract changes.
