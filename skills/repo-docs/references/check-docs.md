# Docs Allowlist Wiring and Migration

Run `scripts/check-docs.sh --help` for scan/staged modes, allowlist glob syntax, and exit codes.
Run `scripts/init-docs-check.sh --help` to install the starter allowlist or print hook/CI templates.

## Wiring Into a Repository

- Copy `scripts/check-docs.sh` into the target repository so hooks and CI do not depend on a local skill install, then run `scripts/init-docs-check.sh --install-allowlist docs` and extend `docs/.docs-allowlist` only for content that satisfies `SKILL.md`.
- Print ready-to-use snippets with `scripts/init-docs-check.sh --print pre-commit` or `--print github-actions`.
- For plain git hooks, resolve the path with `git rev-parse --git-path hooks/pre-commit` (linked worktrees share main-repo hooks and `core.hooksPath` may relocate them). Inspect before editing; insert the `--staged` check before any final `exec`/`exit` without overwriting, or configure pre-commit/husky/lefthook directly.

## Migrating an Existing Docs Directory

Audit first with `scripts/check-docs.sh --allowlist <target-allowlist> docs` without modifying the repo, move surviving knowledge into allowlisted docs, relocate process content per `SKILL.md`, delete the rest, then commit the allowlist and enable the hook.
