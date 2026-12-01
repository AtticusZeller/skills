# Thin Repository AGENTS.md Example

Keep a project's root `AGENTS.md` thin (~35-50 lines) and limit it to three sections: module
boundaries and spec/verify index, deterministic gate commands, and workflow hooks with a `/correct`
Rule Table. Global preferences belong in `~/.codex/AGENTS.md`; tutorials, directory trees, and
plans do not belong in `AGENTS.md`.

```markdown
# Project Agent Guide

## 1. Module Boundaries & Spec / Verify Index

| Path | Ownership |
|---|---|
| `src/core/` | Domain model and invariants (no I/O or CLI imports) |
| `src/pipeline/` | Data loading, transforms, and training/serving entry points |
| `tests/` | Deterministic unit and integration tests |

- Method specs and experiment records: `docs/<topic>-spec.md`, `docs/experiments.md` (governed by `docs/.docs-allowlist`).
- Runtime verification skill: `.agents/skills/verify-<repo>/SKILL.md` (symlinked from `.claude/skills/verify-<repo>`).

## 2. Deterministic Gate Commands

Run in order on changed files and stop at the first failure:

| Layer | Gate | Command |
|---|---|---|
| L2 | Unit & integration tests | `uv run pytest` |
| L2 | Lint & format (changed files) | `uv run ruff check <files> && uv run ruff format --check <files>` |
| L2 | Type check | `uv run ty check <files>` |
| L2 | Import boundaries | `uv run tach check` |
| L2 | Allowlisted docs check | `bash ~/.agents/skills/repo-docs/scripts/check-docs.sh docs` |
| L3 | Real runtime verification | Follow `.agents/skills/verify-<repo>/SKILL.md` (or smoke command) |

## 3. Workflow Hooks & Rule Table

- Planning & confirmation: `/plan-issue` (Coordinator).
- Implementation & PR delivery: `/ship-issue` (Owner, 1 issue = 1 owner = 1 PR).
- Independent verification: `/verify-pr` (Verifier, never the PR author).
- Bug investigations: `principle-fix-root-causes` (reproduce and prove root cause before editing).
- Repository documentation: `repo-docs` (sync allowlisted docs in the final commit before code-ready).
- Repeated agent mistakes: `/correct` (promote rules below to L1-L3 checks, delete L1 rows, and shrink L2 rows to pointers).

| Rule | Enforced by |
|---|---|
| Domain modules (`src/core/`) never import adapters or I/O | `uv run tach check` (L2) |
| Derive serving configs from training configs rather than mutating YAML | judgment (L4) |
```
