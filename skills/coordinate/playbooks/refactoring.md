---
metadata:
  sources: .
  sources-verifier: verify-pr
  requires-scout: how why blast-radius
  requires-owner: principle-test-behavior-not-implementation principle-subtract-before-you-add principle-laziness-protocol principle-migrate-callers-then-delete-legacy-apis principle-prove-it-works principle-minimize-reader-load principle-sequence-verifiable-units
  requires-verifier: principle-minimize-reader-load
---

# Playbook: Refactoring

Multi-agent workflow for behavior-preserving structural changes. The contract stays fixed while structure changes. Coordinator owns the contract, GitHub publishing (RFCs, issues, PRs, verdicts, follow-ups), and human communication.

## Scope & Routing Boundaries

- **Behavior-preserving only**: if the refactor uncovers a real bug or missing feature, report it separately for follow-up and keep the reshape within the pinned contract.
- **Behavior-changing redesign**: name it explicitly and route to [playbooks/issue-delivery.md](issue-delivery.md) (starting with `/design-rfc`).
- **Large cross-cutting migration**: decompose via `/design-rfc` and phased `/plan-issue` slices (non-overlapping worktree scopes, optional `/show-me-your-work` decision log), then run this playbook per phase or group related parallel slices into one batch PR.

## Workflow

1. **Establish the contract (Coordinator, optional read-only Scout)**:
   - Trace affected modules via `/how`, `/why`, and `/blast-radius` (parallel read-only Scouts when wide) to establish ownership, historical rationale, and non-grep risks.
   - Name the missing domain structure per `/principle-model-the-domain`. Leave clear local code alone unless the reshape deletes branches or invalid states rather than adding indirection.
   - Sketch the module layout, types and call graph you would choose today (`/principle-foundational-thinking`, `/principle-redesign-from-first-principles`). When the reshape crosses a function or module boundary, settle interfaces via `/architect` (or `/design-rfc` for cross-cutting boundaries) first.
   - For work with a GitHub Issue, record the contract, target shape and non-goals via `/plan-issue`. Group related slices before dispatch.

2. **Dispatch Owner (worktree execution)**:
   - For an open, unblocked Issue, use the [dispatch syntax](../SKILL.md#2-worker-lifecycle-via-handoffpy) with `--playbook refactoring --role owner --contract <contract>` in the Issue worktree. For [issue-free work](issue-free.md), state the contract once. Include the behavior pin, equivalence checks and reader-load criteria in the brief. Require independent equivalence runs for reviews. For local-only work return the evidence and stop before step 3.
   - Owner executes in strict sequence:
     1. **Pin behavior first**: write characterization tests, snapshots, or an equivalence harness asserting observable behavior (`/principle-test-behavior-not-implementation`) before moving structure. Typecheck and lint are not a pin.
     2. **Subtract before adding** (`/principle-subtract-before-you-add`): delete dead code, collapse single-caller wrappers, drop redundant validators, and remove orphan references. Keep the smallest change that reaches the target shape (`/principle-laziness-protocol`).
     3. **Reshape & delete legacy APIs in one wave** (`/principle-migrate-callers-then-delete-legacy-apis`): move in small steps that keep the pin green, migrate every caller and delete the old API without compatibility shims or dual paths, and spot-check renames across strings, docs, and tests.
     4. **Prove equivalence & check reader load** (`/principle-prove-it-works`, `/principle-minimize-reader-load`): prove unchanged behavior on the real artifact (old-vs-new output diff, replayed baseline, or target-repo runtime check via `verify-<repo>` or `runtime-surfaces.md`), or run focused slice equivalence checks and note deferred cross-slice/full-artifact checks when batched. Revert any reshape that fails to reduce layers or hidden mutable state.
     5. **Order commits & polish** (`/principle-sequence-verifiable-units`): rebase into small green slices (subtraction, then reshape, then cleanup), cover baseline checks silently (or focused slice checks plus deferred-check notes when batched), and clean stale comments (`/clean-comments` when applicable). For Issue delivery, return a `delivery-receipt` after the authorized branch push.
   - If an uncovered bug, missing contract, or failed assumption blocks safe completion, halt affected work and send `[STOP-THE-LINE]` without folding behavior changes in.

3. **Publish PR (Coordinator, when authorized)**:
   - For a batch, integrate the related slice branches into one combined PR linking all included issues. Use `start-task.sh --template` from `/ship-issue`, omitting `Closes` for issue-free work. Open or update the PR with the structural changes, behavior pin, equivalence proof (or deferred batch checks) and reader-load delta.

4. **Dispatch independent Verifier (`/verify-pr` + refactoring audit)**:
   - Dispatch one strictly read-only Verifier distinct from all Owners against PR `headRefOid` (`patch-id.sh` for rebase carry-forward). Alongside `/verify-pr`, Verifier independently audits five refactoring invariants and returns a `verification-receipt`:
     1. Behavior pin captures observable behavior prior to structural moves (not typecheck/lint only).
     2. Legacy APIs, dead branches, and renamed symbols have no leftover shims or stale non-code references.
     3. The Verifier must independently run the real-artifact equivalence check, even with complete Owner evidence. For a batch, cover combined seams and deferred checks in that run.
     4. Net reader load decreased (layers or hidden mutable state); mark zero-benefit churn as `Blocking`.
     5. Zero unrequested behavior changes or speculative scope creep.

5. **Handle verdict & relay to human (Coordinator)**:
   - On `FAIL`: apply [Coordinator triage](../SKILL.md#3-batch-related-parallel-work--guard-merges); once accepted fixes re-push (or disputed blockers return for recheck), refresh the PR (re-integrating if batched) and resume the Verifier for targeted re-verification.
   - On `PASS` or `PASS+NOTES`: track split-out bugs, follow [verdict publication](../../verify-pr/SKILL.md#3-validate-and-publish-verdict) and send the human the `<= 5`-line Refactoring Decision Relay below.
   - On `[STOP-THE-LINE]`: resolve blockers before resuming. Ask only for outstanding scope decisions. Update the Issue when applicable.

## Decision Relay (`<= 5` lines)

- Verdict: `[VERDICT: PASS|PASS+NOTES|FAIL]` — `<PR URL>`
- Structure & Pin: `<structural change shipped; behavior pin held>`
- Equivalence & Reader Load: `<real-artifact proof; concrete reader-load delta>`
- Kept / Reverted & Findings: `<what shipped vs reverted/split; findings or None.>`
- Human Decision: `<Ready to merge | specific choice or extra check>`

Adapted from `pstack/skills/poteto-mode/playbooks/refactoring.md` in [cursor/plugins](https://github.com/cursor/plugins) (MIT License, Copyright (c) 2026 Lauren Tan).
