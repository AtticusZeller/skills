# Playbook: Refactoring

Multi-agent workflow for behavior-preserving structural changes. The contract stays fixed while structure changes. Coordinator owns the contract, GitHub publishing (RFCs, issues, PRs, verdicts, follow-ups), and human communication.

## Scope & Routing Boundaries

- **Behavior-preserving only**: if the refactor uncovers a real bug or missing feature, report it separately for follow-up and keep the reshape within the pinned contract.
- **Behavior-changing redesign**: name it explicitly and route to [playbooks/issue-delivery.md](issue-delivery.md) (starting with `/design-rfc`).
- **Large cross-cutting migration**: decompose via `/design-rfc` and phased `/plan-issue` slices (non-overlapping worktree scopes, optional `/show-me-your-work` decision log), then run this playbook per phase or group related parallel slices into one batch PR.

## Workflow

1. **Ground, shape & confirm contract (Coordinator, optional read-only Scout)**:
   - Trace affected modules via `/how`, `/why`, and `/blast-radius` (parallel read-only Scouts when wide) to establish ownership, historical rationale, and non-grep risks.
   - Name the missing domain structure per `/principle-model-the-domain`. Leave clear local code alone unless the reshape deletes branches or invalid states rather than adding indirection.
   - State the target module layout, types, and call graph; when the reshape crosses a function or module boundary, settle interfaces via `/architect` (or `/design-rfc` for cross-cutting boundaries) first.
   - For GitHub delivery, record the contract, target shape and non-goals via `/plan-issue` and wait for `[CONFIRMED]`. Group related slices before dispatch.

2. **Dispatch Owner (worktree execution)**:
   - For tracked work, use the [dispatch syntax](../SKILL.md#2-worker-lifecycle-via-handoffpy) with `--playbook refactoring --role owner --contract <contract>` in the Issue worktree. For explicitly untracked work, state the contract once and follow the [local execution contract](local.md). Include the pin, equivalence checks and reader-load criteria in local briefs. Require independent equivalence runs for requested reviews. Stop after local verification without pushing or publishing.
   - Owner executes in strict sequence:
     1. **Pin behavior first**: write characterization tests, snapshots, or an equivalence harness asserting observable behavior (`/principle-test-behavior-not-implementation`) before moving structure. Typecheck and lint are not a pin.
     2. **Subtract before adding** (`/principle-subtract-before-you-add`): delete dead code, collapse single-caller wrappers, drop redundant validators, and remove orphan references. Revert speculative cleanups that do not serve the target shape.
     3. **Reshape & delete legacy APIs in one wave** (`/principle-migrate-callers-then-delete-legacy-apis`): move in small steps that keep the pin green, migrate every caller and delete the old API without compatibility shims or dual paths, and spot-check renames across strings, docs, and tests.
     4. **Prove equivalence & check reader load** (`/principle-minimize-reader-load`): prove unchanged behavior on the real artifact (old-vs-new output diff, replayed baseline, or target-repo runtime check via `verify-<repo>` or `runtime-surfaces.md`), or run focused slice equivalence checks and note deferred cross-slice/full-artifact checks when batched. Revert any reshape that fails to reduce layers or hidden mutable state.
     5. **Order commits & polish** (`/principle-sequence-verifiable-units`): rebase into small green slices (subtraction, then reshape, then cleanup), cover baseline checks silently (or focused slice checks plus deferred-check notes when batched), and clean stale comments (`/clean-comments` when applicable). For tracked delivery, push the branch and return a Refactoring Receipt (template 2).
   - If an uncovered bug, missing contract, or failed assumption blocks safe completion, halt affected work and send `[STOP-THE-LINE]` (template 4) without folding behavior changes in.

3. **Publish PR (Coordinator, tracked delivery only)**:
   - For a batch, integrate the related slice branches into one combined PR linking all included issues. Synthesize Owner's Refactoring Receipt(s) into a concise PR body (`start-task.sh --template` from `/ship-issue`) summarizing the structural reshape, behavior pin, equivalence proof (or deferred batch checks), and reader-load delta, then open or update the PR on GitHub.

4. **Dispatch independent Verifier (`/verify-pr` + refactoring audit)**:
   - Dispatch one strictly read-only Verifier distinct from all Owners against PR `headRefOid` (`patch-id.sh` for rebase carry-forward). Alongside `/verify-pr`, Verifier independently audits five refactoring invariants and returns a Refactoring Verification Receipt (template 3):
     1. Behavior pin captures observable behavior prior to structural moves (not typecheck/lint only).
     2. Legacy APIs, dead branches, and renamed symbols have no leftover shims or stale non-code references.
     3. The Verifier must independently run the real-artifact equivalence check, even with complete Owner evidence. For a batch, cover combined seams and deferred checks in that run.
     4. Net reader load decreased (layers or hidden mutable state); mark zero-benefit churn as `Blocking`.
     5. Zero unrequested behavior changes or speculative scope creep.

5. **Handle verdict & relay to human (Coordinator)**:
   - On `FAIL`: apply [Coordinator triage](../SKILL.md#3-batch-related-parallel-work--guard-merges); once accepted fixes re-push (or disputed blockers return for recheck), refresh the PR (re-integrating if batched) and resume the Verifier for targeted re-verification.
   - On `PASS` or `PASS+NOTES`: track split-out bugs, follow [verdict publication](../../verify-pr/SKILL.md#3-validate-and-publish-verdict) and send the human the `<= 5`-line Refactoring Decision Relay (template 5).
   - On `[STOP-THE-LINE]`: align with the human, update the contract/issue, and re-confirm before resuming.

Adapted from `pstack/skills/poteto-mode/playbooks/refactoring.md` in [cursor/plugins](https://github.com/cursor/plugins) (MIT License, Copyright (c) 2026 Lauren Tan).
