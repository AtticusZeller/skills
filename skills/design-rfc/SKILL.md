---
name: design-rfc
description: Lightweight workflow to create or iterate a GitHub design RFC, roadmap, or tracking issue before implementation planning. Aligns goals, module and interface boundaries, and expected verification evidence without implementation details or gate checklists, then hands off converged decisions to plan-issue. Use for /design-rfc.
disable-model-invocation: true
---

# Design RFC

Author or update a lightweight GitHub design RFC, roadmap, or tracking issue to align on architecture and verification goals before implementation planning.

## Scope

Cover only the three items needed to align with the human:
1. **Goal & problem**: what capability or change is needed and why now (link existing specs instead of restating them).
2. **Modules & interfaces**: owning modules, subsystem boundaries, public interfaces, and key trade-offs or non-goals.
3. **Expected verification evidence**: runtime scenarios, metrics, or visual artifacts that will prove the design works (or `N/A` if not needed).

Keep implementation details, file-by-file change lists, and repo gate commands out of the design RFC.

## Workflow

1. Read relevant codebase boundaries (use `/how` or `/why` when helpful) so the proposal rests on verified repo facts.
2. Create or update the RFC issue via the CLI helper (`--help` lists flags; it enforces the `[RFC]` / `[RFC / <Topic>]` title prefix, renders or validates the 3 RFC sections, and attaches `rfc` label when present):

```bash
uv run <this-skill>/scripts/rfc-issue.py create --title "<title>" [--topic "<topic>"] [--repo owner/repo] \
  --goal "..." --modules "..." --verification "..." [--open-questions "..."]

uv run <this-skill>/scripts/rfc-issue.py edit <issue> [--repo owner/repo] [--title "<title>"] [--topic "<topic>"] \
  [--goal "..."] [--modules "..."] [--verification "..."] [--open-questions "..."]
```

Any section flag also accepts `@path` to read from a file, or pass `--body-file <path>` for a full Markdown draft.

3. Iterate in comments or issue edits until the human settles the design, keeping open choices explicit as options.
4. Once converged, hand the RFC link to `/plan-issue` to split it into single-owner implementation contract issue(s) (`1 issue = 1 owner = 1 PR`).
