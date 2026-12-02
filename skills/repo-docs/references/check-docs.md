# Check repository docs

Run these commands from the repository root after you copy `check-docs.sh` into `scripts/`:

```bash
bash scripts/check-docs.sh docs
bash scripts/check-docs.sh docs --readme --agents
bash scripts/check-docs.sh --readme-only
bash scripts/check-docs.sh --agents-only
bash scripts/check-docs.sh --readme-only --agents
bash scripts/check-docs.sh --staged docs --readme --agents
bash scripts/check-docs.sh --staged --readme-only README.md
```

`check-docs.sh docs` and `check-docs.sh --staged docs` check only the docs allowlist. Add `--readme` and/or `--agents` to check root doc line counts alongside the allowlist. Use `--readme-only` or `--agents-only` to skip the allowlist (combining `--readme-only --agents` or `--agents-only --readme` checks both root files without a `docs/` directory). Each flag takes an optional file path and defaults to `README.md` or `AGENTS.md` in the current directory. Put `DOCS_DIR` before `--readme` or `--agents` to use the default paths in combined mode.

By default, the checker reads the working tree. `--staged` reads the Git index and ignores unstaged changes. Every checked root doc must exist in the index. Pass a path relative to the current directory or an absolute path inside the repository.

Use `--readme-warn N` and `--readme-max N` (defaults `100` and `150`), and `--agents-warn N` and `--agents-max N` (defaults `60` and `100`), to override thresholds. Values must be non-negative integers, and each warning threshold cannot exceed its maximum. The count includes blank lines and a final line without a newline.

| Root doc length (`README.md` / `AGENTS.md`) | Output | Exit status |
|---|---|---|
| At or below the warning threshold | None | 0 |
| Above the warning threshold, at or below the maximum | `[WARN]` on standard output | 0 |
| Above the maximum | `[FAIL]` on standard error | 1 |

In combined mode, either policy violation results in exit status 1. Invalid arguments or unreadable inputs result in exit status 2. Run `scripts/check-docs.sh --help` for allowlist glob syntax.

## Run the check in a hook or CI

- Copy `scripts/check-docs.sh` into the target repository so hooks and CI can run without a local skill install. Use `scripts/init-docs-check.sh --install-allowlist docs` to create the starter allowlist and `--print agents` for the starter `AGENTS.md` template. Adjust them within the policy in [`SKILL.md`](../SKILL.md).
- Run `scripts/init-docs-check.sh --print pre-commit` or `--print github-actions` for a configuration template. Append `--readme --agents` to the check command, or use `--readme-only --agents` if the repository has no docs directory.
- For a plain Git hook, locate it with `git rev-parse --git-path hooks/pre-commit`. Read the existing hook. Insert the `--staged` check before any final `exec` or `exit`. Preserve the existing commands. You can also configure pre-commit, Husky, or Lefthook.

## Migrate an existing docs directory

Run `scripts/check-docs.sh --allowlist <target-allowlist> docs` to audit without changing the repository. Move the knowledge you need to keep into allowed documents. Move plans and discussions to the places specified in [`SKILL.md`](../SKILL.md). Commit the allowlist, then enable the hook.
