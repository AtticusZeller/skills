# Explicitly untracked work

For an authorized change without GitHub tracking, keep work local to the assigned checkout. Use `issue-delivery/plan-issue` for read-only investigation.

- **Owner**: implement the agreed scope. Verify the final version and report the changes, checks, artifacts and gaps.
- **Verifier**: stay read-only and independent of every author. Audit the diff and original evidence. Report PASS or FAIL for the agreed criteria with the inspected revision, concrete findings, independent runs and gaps.

Return a plain result to the Coordinator (`worker_done` on Orca). Leave GitHub operations and tracked receipts out of this assignment.
