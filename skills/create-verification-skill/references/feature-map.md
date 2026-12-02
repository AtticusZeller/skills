# Feature Map

`features/README.md` indexes what `verify-<repo>` proves using `./<file>.md` links. Describe
user-visible behavior, never internal details; `scripts/check-verify-skill.sh` checks `./` index
links and the four H2 headings.

## What counts as a feature

A feature is a user-visible entry point judged by its observable result (CLI, API, UI, or script).
Start with up to 3–5 highest-value features (or every user-visible behavior in small repos) and list
every entry point under `How to reach it`.

## File shape

Start with an H1 and a short summary of the observable behavior, then four H2 sections in order:

1. `Sub-features`: short IDs with one-line descriptions.
2. `How to reach it`: every user entry point (command, route, UI path, script).
3. `Driving it`: preconditions, concrete drive steps, and observable pass criteria.
4. `Gotchas`: traps or unmet preconditions that invalidate a run (never weaken a step to pass).

## Example

```markdown
# Search records

Filters stored records by query and returns matching items as text or JSON.

## Sub-features
- `search-basic`: keyword match over seeded records.
- `search-json`: machine-readable JSON output.

## How to reach it
- `myapp search <query> [--json]`

## Driving it
Preconditions: doctor passes; fixture database exists at `$RUN_DIR/verify.db`.
- Run `myapp search alpha --db "$RUN_DIR/verify.db" --json`: exits 0 and prints a JSON array containing `alpha` without `beta`.

## Gotchas
- An unseeded path silently creates an empty database and exits 0; verify the fixture exists first.
```
