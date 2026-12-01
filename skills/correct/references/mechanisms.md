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
  package the caller does not depend on, or a process or service interface (see
  `principle-boundary-discipline`). Agents copy whatever they can import. A leading underscore
  (`_module.py`, exports only through `__init__.py`) is a naming convention, not L1:
  `from pkg._module import x` still works. Enforcing boundaries statically with `tach` (or
  `import-linter`) is L2.
- **Generated lists.** A registry built from a decorator or entry points replaces a list that
  is edited by hand in several files.

## L2 types, lint, tests

- **Types.** Use `ty` or `pyright`: `Literal` and `Enum` for closed sets of values, `NewType`
  for IDs that must not mix, dataclasses with `frozen=True` for values that must not change, and
  `@overload` to rule out invalid argument combinations.
- **Cross-directory import boundaries and public interfaces (`tach`).** Prioritize `tach`
  (`tach.toml`, run via `uv run tach check`) when a repository needs static module boundaries (see
  `principle-boundary-discipline`). Unlike pure dependency-direction linters, `tach` enforces both
  dependency direction (`[[modules]]` with `depends_on`) and public module interfaces
  (`[[interfaces]]` with `expose` and `from`), and supports incremental adoption—start by declaring
  only the modules you want to lock down, or mark noisy modules `unchecked = true` while migrating
  (`uv run tach sync` populates existing edges):

  ```toml
  source_roots = ["src"]

  [[modules]]
  path = "project.models"
  depends_on = ["project.io"]

  [[modules]]
  path = "project.io"
  depends_on = []

  [[interfaces]]
  expose = ["load_checkpoint", "CheckpointConfig"]
  from = ["project.io"]
  ```

  Keep `import-linter` as an alternative when the repository already uses it.
- **Banned high-risk or legacy APIs (`ruff` `TID251`).** Enable `TID` (or `TID251`) and configure
  `flake8-tidy-imports.banned-api` in `pyproject.toml` with a `msg` that names the exact
  replacement:

  ```toml
  [tool.ruff.lint]
  select = ["E", "F", "TID"]

  [tool.ruff.lint.flake8-tidy-imports.banned-api]
  "torch.load".msg = "Use project.io.load_checkpoint (enforces weights_only=True)."
  "yaml.load".msg = "Use yaml.safe_load."
  "project.legacy.load_data".msg = "Use project.data.open_dataset."
  ```

- **Ratchet for widespread patterns.** Use a check that counts occurrences and fails only when
  the count goes up, or a baseline file of current violations that may only shrink.
- **Layered test structure with unit-test import boundaries.** Start with two default tiers:
  `tests/unit/` (fast, isolated, deterministic) and `tests/integration/` (real adapters, I/O, or
  multi-module wiring). Add `tests/contract/` or `tests/regression/` only when real external
  contracts or recurring regressions warrant them. Enforce import boundaries on `tests/unit/` so
  unit tests cannot import database, network, hardware, or heavy training adapters:
  - In `tach.toml`, declare a `tests.unit` module whose `depends_on` lists only pure domain
    modules (excluding `project.db`, `project.hardware`, `project.adapters`, `project.train`).
  - For third-party I/O, database, network, hardware, or distributed libraries, add a nested
    `tests/unit/ruff.toml` extending the root config:

    ```toml
    extend = "../../pyproject.toml"

    [lint.flake8-tidy-imports.extend-banned-api]
    "psycopg".msg = "Move database tests to tests/integration/."
    "httpx".msg = "Move network tests to tests/integration/."
    "requests".msg = "Move network tests to tests/integration/."
    "torch.distributed".msg = "Move distributed/hardware tests to tests/integration/."
    ```

- **Behaviour tests.** Test through the public entry point with small tensors on CPU (see
  `principle-test-behavior-not-implementation`). A test that mocks the code it claims to test is
  checking internals and will either stay green when behaviour breaks or fail on harmless
  refactors.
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
