---
metadata:
  sources: .
  sources-verify-pr: verify-pr
---

# Issue-free implementation and review

Use when the user authorizes work without a GitHub Issue. Route read-only planning to `issue-delivery/plan-issue`.

- **Owner**: implement on a topic branch. Verify the final revision and return changes, checks, artifacts and gaps. Commit only within scope.
- **Verifier** (`verifier`): independently review a checkout read-only. Report PASS or FAIL with the revision, original evidence, independent runs, findings and gaps.
- **Coordinator**: for local-only requests return the result and stop. To land on `main`, push the topic branch and open or update a PR when authorized. Include the agreed scope, acceptance criteria and evidence. Omit `Closes` when there is no Issue.
- **PR review** (`verify-pr`): the Coordinator dispatches a reviewer independent of all authors with `--target "org/repo (PR #14)"` and `--goal` covering the agreed criteria. Follow `/verify-pr` on `headRefOid` and return `verification-receipt`. Use the [same triage and recheck process](issue-delivery.md#workflow) after review.

Workers return results to the Coordinator (`worker_done` on Orca). Merge only the independently approved PR head with explicit merge authorization.
