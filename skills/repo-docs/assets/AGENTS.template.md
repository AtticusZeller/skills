# <Project Name> · Agent Guide

<One-sentence project scope>. See [README.md](README.md) for setup and usage.

## Boundaries

- <Architectural or runtime boundary that code alone does not stop an agent from breaking.>
- <Environment, isolation, or data-storage invariant.>
- <Immutability, compatibility, or VCS/LFS rule.>

## Module Map

| Path | Owns / Interfaces |
|---|---|
| `<src/>` | <Core package ownership and public entry points.> |
| `<tests/>` | <Test suite scope and fixtures.> |
| `<scripts/>` | <Deterministic helper and validation entry points.> |

## Gate Commands

| Check | Command |
|---|---|
| <Lint / typecheck> | `<command>` |
| <Test suite> | `<command>` |
| <Docs check> | `bash scripts/check-docs.sh docs --readme --agents` |

## Workflow Hooks

- <Project or global skills to load and when.>
- <Authoritative design or reference doc links.>

## Enforcement

| Rule | Enforced by |
|---|---|
| <Checked invariant> | `<command or CI check>` |
| `README.md` (`<= 150`) and `AGENTS.md` (`<= 100`) length | `bash scripts/check-docs.sh docs --readme --agents` |
| <Judgment rule that no tool can decide> | Code review (`L4`) |
