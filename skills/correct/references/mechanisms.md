# Layers and Proof

Use whatever tooling the repository already has before adding a new tool. Pick the strongest layer
that stops the mistake class and stop there.

## Layers (L1–L5)

- **L1 architecture.** Make the wrong state impossible to represent or write. Give each piece of
  state one owner, keep one supported path, derive duplicated lists from one source, hide internals
  behind real package or process boundaries, and delete dead paths an agent might copy.
- **L2 types, lint, tests.** Turn invalid states into static errors or failing tests. Prefer narrow
  types, banned-API or import-boundary rules whose error messages name the replacement, and
  behavior tests through public entry points. When a legacy pattern is widespread, ratchet so only
  new occurrences fail.
- **L3 runtime.** Catch failures when executing the real entry point: a smoke run, startup or
  boundary validation, runtime assertions, or the repository's `verify-<repo>` skill.
- **L4 written rule.** Prose in `AGENTS.md` or `CLAUDE.md` only for judgment calls no automated
  check can decide.
- **L5 human.** Checks no tool can reach: real hardware, credentials, or qualitative taste. Give
  the exact command, where to run it, and the pass criterion in the issue.

## Prove the check

A new check counts only after you see it fail on the mistake it is meant to stop:

1. Take a real past occurrence (bad commit diff or flagged review line), or the smallest equivalent
   reproduction when the code has moved on, and state which you used.
2. In a scratch worktree or temporary unpushed commit on top of the fix, reintroduce only the old
   wrong behavior while keeping the new check, its config, and its tests intact. Never revert a
   commit that removes the check along with the fix.
3. Run the repository's local check command. It must fail specifically from the new check (rule ID,
   test name, or message naming the fix); an unrelated failure does not count.
4. Discard the reintroduced wrong behavior and rerun the same command. It must pass.
5. Record the occurrence reference, reintroduced diff, and both outputs under the matching
   `Verification` item in the pull request, stating what specific behavior or invariant was proven.
