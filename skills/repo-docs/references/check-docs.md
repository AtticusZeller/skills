# Check repository docs

Run these commands from the repository root after you copy `check-docs.sh` into `scripts/`:

```bash
bash scripts/check-docs.sh docs
bash scripts/check-docs.sh docs --readme
bash scripts/check-docs.sh --readme-only
bash scripts/check-docs.sh --staged docs --readme
bash scripts/check-docs.sh --staged --readme-only README.md
```

`check-docs.sh docs` and `check-docs.sh --staged docs` check only the docs allowlist. Add `--readme` to check both the allowlist and the README. Use `--readme-only` to skip the allowlist. Either flag takes an optional file path and defaults to `README.md` in the current directory. Put `DOCS_DIR` before `--readme` to use the default README path in combined mode.

By default, the checker reads the working tree. `--staged` reads the Git index and ignores unstaged changes. The README must exist in the index. Pass a path relative to the current directory or an absolute path inside the repository.

Use `--readme-warn N` and `--readme-max N` to override the defaults of 100 and 150 lines. Both values must be non-negative integers, and the warning threshold cannot exceed the maximum. The count includes blank lines and a final line without a newline.

| README length | Output | Exit status |
|---|---|---|
| At or below the warning threshold | None | 0 |
| Above the warning threshold, at or below the maximum | `[WARN]` on standard output | 0 |
| Above the maximum | `[FAIL]` on standard error | 1 |

In combined mode, either policy violation results in exit status 1. Invalid arguments or unreadable inputs result in exit status 2. Run `scripts/check-docs.sh --help` for allowlist glob syntax.

## Run the check in a hook or CI

- Copy `scripts/check-docs.sh` into the target repository so hooks and CI can run without a local skill install. Use `scripts/init-docs-check.sh --install-allowlist docs` to create the starter allowlist. Adjust it within the policy in [`SKILL.md`](../SKILL.md).
- Run `scripts/init-docs-check.sh --print pre-commit` or `--print github-actions` for a configuration template. Append `--readme` to the check command, or replace `docs` with `--readme-only` if the repository has no docs directory.
- For a plain Git hook, locate it with `git rev-parse --git-path hooks/pre-commit`. Read the existing hook. Insert the `--staged` check before any final `exec` or `exit`. Preserve the existing commands. You can also configure pre-commit, Husky, or Lefthook.

## Migrate an existing docs directory

Run `scripts/check-docs.sh --allowlist <target-allowlist> docs` to audit without changing the repository. Move the knowledge you need to keep into allowed documents. Move plans and discussions to the places specified in [`SKILL.md`](../SKILL.md). Commit the allowlist, then enable the hook.
