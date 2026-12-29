---
metadata:
  requires-architecture: principle-boundary-discipline principle-minimize-reader-load principle-subtract-before-you-add principle-migrate-callers-then-delete-legacy-apis
  requires-correctness: principle-test-behavior-not-implementation
  requires-contract: repo-docs neat-freak technical-writing unslop
---

# Read-only review lenses

Trace the assigned lens beyond the diff at the pinned head. Report evidence (`path:line`, expected vs actual impact) and missing probes. Work independently without delegating. The Lead owns runtime checks, severity and the verdict. Follow [publication ownership](../SKILL.md#3-validate-and-publish-verdict).

## Architecture

Identify misplaced responsibility across modules, layers and files. A wrong result alone is not a boundary violation. Prompts, docs and configs should serve their reader and cite facts owned elsewhere. Look for leaked tunable policy, needless abstraction, duplicated truth, hidden reader load, leftover callers, shims and stale references. Apply `/principle-boundary-discipline`, `/principle-minimize-reader-load`, `/principle-subtract-before-you-add` and `/principle-migrate-callers-then-delete-legacy-apis`.

## Correctness

Check logic, computations and data transformations against the contract using realistic inputs. Treat numerical differences as defects only when they break a stated contract or demonstrably change behavior. Check that tests prove observable outcomes (`/principle-test-behavior-not-implementation`) and identify performance regressions or redundant work on realistic workloads.

**Do not preemptively add defensive logic for rare exceptions; let failures surface directly and clearly.** Require a real scenario or explicit recovery contract before recommending a catch, guard or fallback. Trace swallowed errors and false success. For example, a missing input may correctly raise; returning an empty result that looks successful can hide the failure.

## Contract

Map each applicable acceptance criterion to evidence. Check scope, `AGENTS.md`, applicable soft rules, `/repo-docs`, diff-induced staleness (`/neat-freak`) and whether the PR Summary walkthrough matches the change. Check the writing with `/technical-writing` and `/unslop`.

## Challenger

Try to disprove each candidate in full repository context. Trace actual callers and compare the base. Cite evidence for each disposition:

- `disproved`: correct in context or ruled out by a passing CI check that covers the exact failure. A green suite alone is insufficient.
- `out-of-scope`: outside the applicable contract, or pre-existing and unaffected by the PR unless explicitly in scope.
- `unresolved`: evidence is insufficient; name the missing check.
- `confirmed`: the evidence still establishes a defect after checking counterexamples. Rarity alone does not disprove it.

## Internal return only

Run the assigned `review` or `challenge` command with all required options (see `--help`). Use `None.` for no findings or gaps. Write only your own receipt through the script, once per assigned role or numbered finding. Reply only with the save confirmation or the blocker.
