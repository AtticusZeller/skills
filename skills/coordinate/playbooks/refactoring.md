# Playbook: Refactoring

Multi-agent workflow for behavior-preserving structural changes. The contract stays fixed while structure changes. Coordinator owns the contract, GitHub publishing (RFCs, issues, PRs, verdicts, follow-ups), and human communication. Message schemas live in [refactoring-templates.md](../references/refactoring-templates.md).

## Scope & Routing Boundaries

- **Behavior-preserving only**: if the refactor uncovers a real bug or missing feature, split it out as a follow-up issue and ship the structural reshape first against the pinned contract.
- **Behavior-changing redesign**: name it explicitly and route to [playbooks/issue-delivery.md](issue-delivery.md) (starting with `/design-rfc`).
- **Large cross-cutting migration**: decompose via `/design-rfc` and phased `/plan-issue` slices (one verifiable PR per phase, non-overlapping worktree scopes, optional `/show-me-your-work` decision log), then run this playbook per phase or group related parallel slices as one batch.

## Workflow

1. **Ground, shape & confirm contract (Coordinator, optional read-only Scout)**:
   - Trace affected modules via `/how`, `/why`, and `/blast-radius` (parallel read-only Scouts when wide) to establish ownership, historical rationale, and non-grep risks.
   - Name the missing domain structure per `/principle-model-the-domain`. Leave clear local code alone unless the reshape deletes branches or invalid states rather than adding indirection.
   - State the target module layout, types, and call graph; when the reshape crosses a function or module boundary, settle interfaces via `/architect` (or `/design-rfc` for cross-cutting boundaries) first.
   - For GitHub-tracked work, record the preserved contract, target shape, and non-goals via `/plan-issue` and wait for `[CONFIRMED]`; for an unissued refactor explicitly requested by the human, state the contract once before dispatch. Group related parallel slices into one batch before dispatch.

2. **Dispatch Owner (worktree execution)**:
   - Send Dispatch Brief (template 1) with the `worker.md` kickoff line. Owner works in an isolated worktree (`start-task.sh` from `/ship-issue` when issue-tracked, or `~/worktrees/<repo>/<branch>`).
   - Owner executes in strict sequence:
     1. **Pin behavior first**: write characterization tests, snapshots, or an equivalence harness asserting observable behavior (`/principle-test-behavior-not-implementation`) before moving structure. Typecheck and lint are not a pin.
     2. **Subtract before adding** (`/principle-subtract-before-you-add`): delete dead code, collapse single-caller wrappers, drop redundant validators, and remove orphan references. Revert speculative cleanups that do not serve the target shape.
     3. **Reshape & delete legacy APIs in one wave** (`/principle-migrate-callers-then-delete-legacy-apis`): move in small steps that keep the pin green, migrate every caller and delete the old API without compatibility shims or dual paths, and spot-check renames across strings, docs, and tests.
     4. **Prove equivalence & check reader load** (`/principle-minimize-reader-load`): prove unchanged behavior on the real artifact (old-vs-new output diff, replayed baseline, or target-repo runtime check via `verify-<repo>` or `runtime-surfaces.md`), or run focused slice equivalence checks and name deferred cross-slice/full-artifact equivalence checks when working in a batch. Revert any reshape that fails to reduce layers or hidden mutable state.
     5. **Order commits & polish** (`/principle-sequence-verifiable-units`): rebase into small green slices (subtraction, then reshape, then cleanup), run standalone baseline checks—or focused slice checks while naming deferred full-suite checks for a batch (reusing valid same-revision CI or equivalent evidence)—clean stale comments (`/clean-comments` when applicable), push the branch, and return a Refactoring Receipt (template 2).
   - If an uncovered bug, missing contract, or failed assumption blocks safe completion, halt affected work and send `[STOP-THE-LINE]` (template 4) without folding behavior changes in.

3. **Publish PR(s) & integrate batch (Coordinator)**:
   - Synthesize each Owner's Refactoring Receipt into a concise PR body (`start-task.sh --template` from `/ship-issue`) summarizing the structural reshape, behavior pin, equivalence proof (or deferred integration checks), and reader-load delta, then open or update the PR(s) on GitHub; for a batch, integrate the related branches before shared verification.

4. **Dispatch independent Verifier (`/verify-pr` + refactoring audit)**:
   - Dispatch one strictly read-only Verifier distinct from all Owners against PR `headRefOid` (`patch-id.sh` for rebase carry-forward)—or against the combined change, seams, and deferred checks across related branches/PRs in one shared integration pass for a batch. Alongside `/verify-pr`, Verifier independently audits five refactoring invariants and returns a Refactoring Verification Receipt (template 3) with findings and evidence attributed per affected revision or PR:
     1. Behavior pin captures observable behavior prior to structural moves (not typecheck/lint only).
     2. Legacy APIs, dead branches, and renamed symbols have no leftover shims or stale non-code references.
     3. Real-artifact equivalence proof passes independently (across the combined change and deferred checks for a batch).
     4. Net reader load decreased (layers or hidden mutable state); mark zero-benefit churn as `Blocking`.
     5. Zero unrequested behavior changes or speculative scope creep.

5. **Handle verdict & relay to human (Coordinator)**:
   - On `FAIL`: route Verifier's detailed receipt back to the affected Owner(s) internally (keep intermediate `FAIL` rounds off the PR timeline); after re-push, refresh the PR(s) (and batch integration view when batched) and re-verify affected paths by default, expanding only when scope, risk, invalid evidence, or mandatory gates require.
   - On `PASS` or `PASS+NOTES`: validate and post the verdict comment per affected PR with accurate revision attribution (`patch-id.sh --template` and `check-verdict.sh` from `/verify-pr`, honoring required per-PR/CI gates), file follow-up issues for any split-out bugs or non-blocking notes, and send the human the `<= 5`-line Refactoring Decision Relay (template 5).
   - On `[STOP-THE-LINE]`: align with the human, update the contract/issue, and re-confirm before resuming.

Adapted from `pstack/skills/poteto-mode/playbooks/refactoring.md` in [cursor/plugins](https://github.com/cursor/plugins) (MIT License, Copyright (c) 2026 Lauren Tan).
