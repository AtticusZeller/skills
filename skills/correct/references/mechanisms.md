# Layers, Tools, and Proof

Pick the strongest layer that stops the mistake class and stop there. For import boundaries and
banned APIs, prefer declarative tools over custom AST scripts; reserve custom AST checks for
domain rules those tools cannot express.

## Layers (L1–L5)

- **L1 architecture.** Make the wrong state impossible to write: required dependency injection at
  one composition root, shared types split out of concrete modules, protocol/adapter registries,
  derived single sources of truth, and deleted dead paths. Existing abstractions do not satisfy L1
  if the wrong code still compiles and runs.
- **L2 types, lint, tests.** Turn invalid states into static errors or failing tests:
  - **Import / layer boundaries:** `tach` (Python default, supports namespace packages);
    `dependency-cruiser` or ESLint `boundaries` (TS/JS).
  - **Banned APIs / singletons (with fix hint):** `ruff` `TID251` (`banned-api` with `msg`,
    locally scoped via nested `ruff.toml` when needed); ESLint `no-restricted-imports` (TS/JS).
  - **Types:** `ty` / `pyright` / `mypy` (`Literal`, `NewType`, `Protocol`); `tsc --strict`
    (discriminated unions, branded types).
  - **Hardcoded values / conventions:** parameterized behavior tests with non-default or inverted
    fixtures (`pytest`, `vitest`/`jest`), not syntax blacklists.
  - **Legacy ratchets:** per-file ignores or baselines so new occurrences fail (avoid module-wide
    warning-only flags).
- **L3 runtime.** Startup or constructor assertions, boundary guards, or the repo's `verify-<repo>`
  smoke run.
- **L4 written rule.** Prose in `AGENTS.md` or `CLAUDE.md` only for judgment calls no check can
  decide.
- **L5 human.** Hardware, credentials, or taste — give the exact command, target, and pass
  criterion.

## Prove the check

1. Take a real past occurrence (bad diff or review line), or the smallest equivalent reproduction.
2. In a scratch worktree or temporary unpushed commit on top of the fix, reintroduce only the old
   wrong behavior while keeping the new check intact. For lint/AST checks, also test a paraphrased
   variant (renamed symbol, alternate syntax, or indirect import) so literal blacklists fail proof.
3. Run the repo's local check command and confirm it fails specifically from the new check.
4. Discard the temporary change, rerun to confirm pass, and record the occurrence, diff, and both
   outputs in the PR `Verification` section.
