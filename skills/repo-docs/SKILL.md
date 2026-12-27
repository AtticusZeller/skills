---
name: repo-docs
description: Separate human-facing README.md from agent-facing AGENTS.md, enforce README and AGENTS length, and keep repository docs limited to knowledge that code and git cannot reproduce. Use when creating, revising, or auditing repository documentation or setting up its checks.
---

# Repo docs

## Before any documentation edit

This rule takes precedence over every documentation update below, including updates triggered by code changes or completed runs. It covers all repository documentation, including README.md and AGENTS.md, regardless of location or format.

1. In chat, present the proposed changes, design trade-offs, and effects on behavior before writing to disk.
2. Wait for explicit user approval of that content. Silence, lack of objection, and requests to continue discussing it do not count.
3. Write only what the user approved. Present new assumptions, safeguards, or error-handling policies for separate approval before adding them.
4. Implement only agreed design decisions. A statement in a document alone does not establish user approval.

## Root documents

- `README.md` is for people. Write it in English by default. State the project's purpose, setup and quickstart, core usage, and links to entry points. Aim for at most 100 lines. The hard limit is 150 lines.
- `AGENTS.md` is the permanent codebase entry point for agents. Write it in English, link to `README.md` without duplicating it, and include only brief `Boundaries`, one compact `Module Map`, deterministic `Gate Commands`, `Workflow Hooks`, and a `Rule | Enforced by` table. Keep only high-signal positive preferences, architectural boundaries, and judgment rules: omit generic defensive prose, temporary roadmaps, issue context, repeated rules, and ASCII diagrams that duplicate tables, and elevate checkable constraints to scripts or hooks. Length (`60` target / `100` max) is enforced by `check-docs.sh --agents`.
- When drafting or revising `README.md` or allowlisted docs, revise in place, prune superseded text, and use `/technical-writing` and `/unslop` as needed. Repository formatters override their prose formatting defaults.

## Allowed repository docs

Code, configuration, tests, and git history are the source of truth for facts they can establish. Store knowledge that only a document can preserve in one authoritative doc and link to it elsewhere.

| Doc | Holds | Contract |
|---|---|---|
| `rfcs/*-rfc.md` | Architecture goals, module and interface boundaries, key trade-offs, core models or formulas, and verification goals | [RFC contract](references/rfc-contract.md) |
| `<topic>-spec.md` | Method definitions, formulas, implementation and reproduction choices, and rationale | [Spec contract](references/spec-contract.md) |
| `experiments.md` | Run identity, configuration, primary metrics, observations, attributed judgments, and evidence gaps | [Experiment contract](references/experiments-contract.md) |
| Figures | Images linked from an RFC, spec, or experiment record | Store beside the linking doc |

`docs/.docs-allowlist` is authoritative and may permit extra types such as an agent rules file. Without an allowlist, use the table above. Label every non-measured judgment by [source](references/judgment-attribution.md).

## Where other material goes

- Put plans, task lists, open questions, discussion, corrections, and deferred topics in GitHub issues and comments. Always pass `-R <owner>/<repo>` to `gh`. Use the repository whose code changes and cross-link issues when the work spans repositories.
- Put change summaries, maintenance history, bug stories, and verification in pull requests and commit messages.
- Inspect the source for code maps and inventories. Generate a map outside the repository if needed. Put reusable commands in an executable script, task-runner target, or test.
- Keep transcripts, terminal output, and debugging history out of the repository. Record the relevant result in its issue, pull request, or experiment record.

## Checks

1. Read `docs/.docs-allowlist` and any docs-directory rules before editing. Update allowlisted docs with the final code commit before verification. Record completed runs in `experiments.md` when applicable.
2. Use `scripts/init-docs-check.sh` to generate starter allowlists, `AGENTS.md` (`--print agents`), and hook templates.
3. Before committing, run `bash <this-skill>/scripts/check-docs.sh docs --readme --agents` for root doc lengths and `docs/` policy (use `--readme-only` / `--agents-only` without `docs/`). See [checker usage](references/check-docs.md) for flags and hook setup.
