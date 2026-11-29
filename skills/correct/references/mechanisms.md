# Mechanisms by Layer

These are examples for Python and PyTorch repositories. Use whatever the repository already has
before you add a new tool.

## L1 architecture

- **One owner per piece of state.** A config value is read from one place and derived everywhere
  else. For example, a serving config is built from the training config, so the two copies cannot
  drift apart.
- **One supported path.** Delete the second training loop, data loader or checkpoint format
  instead of documenting which one to use.
- **Real package boundaries.** Keep internals where the wrong import cannot resolve: a separate
  package the caller does not depend on, or a process or service interface. Agents copy whatever
  they can import. A leading underscore (`_module.py`, exports only through `__init__.py`) is a
  naming convention, not L1: `from pkg._module import x` still works. An import-linter contract
  that forbids it is L2.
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
2. In a scratch worktree or an unpushed temporary commit on top of the change, reintroduce only
   the old wrong behaviour, such as the bad lines of that commit. Keep the new check, its config
   and its tests unchanged. Do not revert a fix commit that also adds the check: that removes
   the check along with the fix, and proves nothing.
3. Run the repository's local check command. It must fail, and the output must show that the
   failure comes from the new check: its rule ID, test name or message, which names the fix. A
   failure from any other check does not count.
4. Discard the reintroduced behaviour and run the same command again. It must pass.
5. Record the SHA of the occurrence, the reintroduced diff, and both outputs in the pull request,
   under the matching `Verification` item.

If no past occurrence can be reapplied, for example because the code has moved on, write the
smallest reproduction that has the same shape, and say so.
