---
metadata:
  sources: .
  sources-owner: ship-issue
  sources-verify-pr: verify-pr
---

# Issue-free implementation and review

Use for authorized work without a governing GitHub Issue. Route read-only planning to `issue-delivery/plan-issue`.

1. **Implement (`owner`)**: follow `/ship-issue` directly or delegate with `--goal` covering the agreed scope and acceptance criteria. Owners return the verified local result.
2. **Review locally (`verifier`)** when requested: independently inspect the assigned revision read-only. Report PASS or FAIL with evidence, findings and gaps.
3. **Publish**: for local-only requests return the result and stop. Otherwise the Coordinator follows `/ship-issue` PR delivery when authorized.
4. **Review PR (`verify-pr`)**: dispatch an independent Verifier with `--target "org/repo (PR #14)"` and `--goal` covering the agreed criteria. Follow the [same triage and recheck process](issue-delivery.md#workflow).

Merge only the independently approved PR head with explicit authorization.
