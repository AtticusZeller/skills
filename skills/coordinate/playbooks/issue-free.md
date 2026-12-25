# Issue-free implementation and review

Use when the user authorizes implementation or review without a GitHub Issue. Git branches, commits and checks remain available within the agreed scope. Route read-only planning to `issue-delivery/plan-issue`.

- **Owner**: implement the agreed scope. Verify the final version and report the changes, checks, artifacts and gaps.
- **Verifier**: stay read-only and independent of every author. Audit the diff and original evidence. Report PASS or FAIL for the agreed criteria with the inspected revision, concrete findings, independent runs and gaps.

Return a plain result to the Coordinator (`worker_done` on Orca). Stop before pushing or publishing.
