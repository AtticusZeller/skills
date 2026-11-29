# Docs Allowlist Check

`scripts/check-docs.sh` fails when a documentation directory holds a file its allowlist does not
permit, and lists the permitted types in the error.

```bash
bash scripts/check-docs.sh [--allowlist FILE] [DOCS_DIR]
```

- `DOCS_DIR` defaults to `docs`; the allowlist defaults to `DOCS_DIR/.docs-allowlist`.
- Inside a git work tree it checks files git would track: tracked, or untracked and not ignored.
  Outside git it checks every file and symlink.
- Exit status: `0` all files allowed, `1` disallowed files found, `2` usage or setup error (missing
  docs directory or allowlist).
- `--allowlist` reads an allowlist from elsewhere, which audits a repository without writing to it.

Run it from the repository root. To check several documentation directories, run it once per
directory.

## Allowlist Format

One glob per line, relative to the docs directory, optionally followed by `# description`. The
description is printed in the error message, so write it for the person who hit the error. Lines
starting with `#` and blank lines are ignored. The allowlist file itself is always permitted.

| Glob | Matches |
|---|---|
| `*` | any characters within one path segment |
| `**/` | zero or more directories |
| `?` | one character other than `/` |

Starting point for a repository with one docs directory per method:

```text
*/*-spec.md          # method spec: definitions, formulas, reproduction choices
*/experiments.md     # experiment records and attributed conclusions
*/figures/*          # figures linked from a spec or experiment record
AGENTS.md            # rules for agents writing docs
```

Add a type only for knowledge that code and git cannot reproduce; plans, logs, overviews, code maps,
and command notebooks do not qualify.

## Wiring It Into a Repository

Copy the script into the repository so hooks and CI do not depend on a local skill install, then
commit both files:

```bash
cp <this-skill>/scripts/check-docs.sh scripts/check-docs.sh
$EDITOR docs/.docs-allowlist
```

pre-commit (`.pre-commit-config.yaml`):

```yaml
repos:
  - repo: local
    hooks:
      - id: check-docs
        name: docs allowlist
        entry: bash scripts/check-docs.sh docs
        language: system
        pass_filenames: false
        always_run: true
```

Plain git hook, when the repository does not use pre-commit:

```bash
printf '#!/bin/sh\nexec bash scripts/check-docs.sh docs\n' > .git/hooks/pre-commit
chmod +x .git/hooks/pre-commit
```

GitHub Actions step, after `actions/checkout`:

```yaml
- name: Docs allowlist
  run: bash scripts/check-docs.sh docs
```

## Migrating an Existing Docs Directory

Run the check with the target allowlist before adding it to the repository, so it lists every file
to migrate without changing anything:

```bash
bash <this-skill>/scripts/check-docs.sh --allowlist /tmp/target-allowlist docs
```

Move each listed file's surviving knowledge into a spec or experiment record, move plans and open
questions into GitHub issues, and delete the rest; then commit the allowlist and enable the hook.
