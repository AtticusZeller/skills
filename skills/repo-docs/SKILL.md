---
name: repo-docs
description: Separate human-facing README.md from agent-facing AGENTS.md, enforce README length, and keep repository docs limited to knowledge that code and git cannot reproduce. Use when creating, revising, or auditing repository documentation or setting up its checks.
---

# Repo docs

## Root documents

- `README.md` is for people. Write it in English by default. State the project's purpose, setup and quickstart, core usage, and links to entry points. Aim for at most 100 lines. The hard limit is 150 lines.
- `AGENTS.md` is the permanent codebase entry point for agents. Write it in English and link to `README.md` without duplicating it. Aim for at most 60 lines; the hard limit is 100 lines.
  - Include brief `Boundaries` for durable invariants and judgments, a single compact `Module Map` table, deterministic `Gate Commands`, `Workflow Hooks`, and a `Rule | Enforced by` table.
  - Keep temporary roadmaps, experiment tracks, and active issue context in GitHub issues. Do not repeat rules across sections or add ASCII diagrams that duplicate the module table.
- For writing or revising docs and `README.md`, use `/technical-writing` and `/unslop` as needed. Repository L2 formatters override their prose formatting defaults.

## Allowed repository docs

Code, configuration, tests, and git history are the source of truth for facts they can establish. Store knowledge that only a document can preserve in one authoritative doc and link to it elsewhere.

| Doc | Holds | Contract |
|---|---|---|
| `<topic>-spec.md` | Method definitions, formulas, implementation and reproduction choices, and rationale | [Spec contract](references/spec-contract.md) |
| `experiments.md` | Run identity, configuration, primary metrics, observations, attributed judgments, and evidence gaps | [Experiment contract](references/experiments-contract.md) |
| Figures | Images linked from a spec or experiment record | Store beside the linking doc |

`docs/.docs-allowlist` is authoritative and may permit extra types such as an agent rules file. Without an allowlist, use the table above. Label every non-measured judgment by [source](references/judgment-attribution.md).

## Where other material goes

- Put plans, task lists, proposals, open questions, discussion, corrections, and deferred topics in GitHub issues and comments. Always pass `-R <owner>/<repo>` to `gh`. Use the repository whose code changes and cross-link issues when the work spans repositories.
- Put change summaries, maintenance history, bug stories, and verification in pull requests and commit messages.
- Inspect the source for code maps and inventories. Generate a map outside the repository if needed. Put reusable commands in an executable script, task-runner target, or test.
- Keep transcripts, terminal output, and debugging history out of the repository. Record the relevant result in its issue, pull request, or experiment record.

## Checks

1. Read `docs/.docs-allowlist` and any docs-directory rules before editing. Update allowlisted docs with the final code commit before verification. Record completed runs in `experiments.md` when applicable.
2. Use `scripts/init-docs-check.sh --help` for starter allowlists and hook templates.
3. Before committing, run `bash <this-skill>/scripts/check-docs.sh docs --readme` for both root README length and `docs/` policy. Use `--readme-only` if there is no `docs/`. See [checker usage](references/check-docs.md) for flags and hook setup.
