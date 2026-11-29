# Mechanisms by Layer

These are examples for Python and PyTorch repositories. Use whatever the repository already has
before you add a new tool.

## L1 architecture

- **One owner per piece of state.** A config value is read from one place and derived everywhere
  else. For example, a serving config is built from the training config, so the two copies cannot
  drift apart.
- **One supported path.** Delete the second training loop, data loader or checkpoint format
  instead of documenting which one to use.
- **Hidden internals.** Name modules with a leading underscore and export only through
  `__init__.py`. Agents copy whatever they can import.
- **Generated lists.** A registry built from a decorator or entry points replaces a list that
  is edited by hand in several files.

## L2 types, lint, tests

- **Types.** Use `ty` or `pyright`: `Literal` and `Enum` for closed sets of values, `NewType`
  for IDs that must not mix, dataclasses with `frozen=True` for values that must not change, and
  `@overload` to rule out invalid argument combinations.
- **Lint whose message names the fix.** Use ruff's `flake8-tidy-imports.banned-api` with a `msg`
  (`"use project.io.load_checkpoint"`), or a banned call or module (`torch.load` without
  `weights_only`). Add import-linter contracts for layering, such as "models must not import
  training".
- **Ratchet for widespread patterns.** Use a check that counts occurrences and fails only when
  the count goes up, or a baseline file of current violations that may only shrink.
- **Behaviour tests.** Test through the public entry point with small tensors on CPU. A test that
  mocks the code it claims to test is checking internals.
- **Small custom checks.** A `pytest` test that walks the source tree with `ast` catches rules
  that ruff cannot express. Its failure message names the replacement.

## L3 runtime

- A tiny-config smoke run of the real entry point.
- Validation at startup: a config schema such as pydantic, or explicit `assert`s on shapes,
  devices and dtypes at module boundaries.
- The repository's `verify-<repo>` skill, if it has one.

## L4 and L5

- **L4.** The text of the rule lives in the agent instruction file's rule table. Each rule says
  which judgment it asks for.
- **L5.** The issue's `Verification` item gives the command to run, where to run it, and the
  pass criterion.

## Prove the check

A new check counts only after you have seen it fail on the mistake it is meant to stop:

1. Take a real past occurrence: the diff of the bad commit, or the line a reviewer flagged.
2. Reapply it in a scratch worktree, or as a temporary commit you do not push. On the fixed
   code, `git revert --no-commit <fix-sha>` is enough.
3. Run the repository's local check command. Confirm that the new check fails, and that its
   message names the fix.
4. Restore the fixed code and run the same command again. It must pass.
5. Record both outputs and the SHA of the occurrence in the pull request, under the matching
   `Verification` item.

If no past occurrence can be reapplied, for example because the code has moved on, write the
smallest reproduction that has the same shape, and say so.
