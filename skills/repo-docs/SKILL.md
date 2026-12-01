---
name: repo-docs
description: Rules for documentation stored in a repository. Docs hold only knowledge that code and git cannot reproduce (method specs, experiment results and who concluded what); plans, discussion, corrections and change summaries go to GitHub issues and pull requests. Use whenever you are about to create, rename, or edit a documentation file in a repository (docs/, *-spec.md, experiments.md, notes, plans, logs, overviews), record an experiment result, or set up the docs allowlist check.
---

# Repo Docs

Code, configuration, tests, and git history are the sole source of truth for anything they can
determine; never restate them in documentation. Repository docs hold only knowledge nothing else
can reproduce, and for that knowledge the doc is the sole source of truth.

## Allowed Repository Docs

| Doc | Holds | Contract |
|---|---|---|
| `<topic>-spec.md` | Method definitions, formulas, implementation/reproduction choices, and rationale | [references/spec-contract.md](references/spec-contract.md) |
| `experiments.md` | Run identity, configuration, primary metrics, observations, attributed judgments, and evidence gaps | [references/experiments-contract.md](references/experiments-contract.md) |
| figures | Images linked from a spec or experiment record | Stored beside the linking doc |

A repository's allowlist (`docs/.docs-allowlist`) is authoritative and may permit extra types (such
as an agent rules file). Without an allowlist, use the table above. Every non-measured judgment
carries its source label per [references/judgment-attribution.md](references/judgment-attribution.md).

## Where Everything Else Goes

- Plans, task lists, proposals, open questions, discussion, corrections, and deferred topics: a
  GitHub issue and its comments (`gh issue create -R <owner>/<repo>`,
  `gh issue comment <n> -R <owner>/<repo>`). Open the issue in the repository whose code the work
  changes (which may differ from the docs repository, e.g., a method submodule); work spanning
  several repositories gets one issue per repository, cross-linked. Always pass `-R` so `gh` never
  targets the current directory's repo by mistake.
- What changed, maintenance history, bug stories, and verification results: pull request
  descriptions and commit messages.
- Code maps, directory trees, module or function inventories: read the code; if a map is needed,
  generate it outside the repository (e.g., `/tmp`) and never commit it.
- Reusable commands: an executable script, task-runner target, or test.
- Terminal output, run transcripts, and debugging history: nowhere durable; distill only the
  relevant result into the issue, pull request, or experiment record that needs it.

## Writing and Sync Rules

1. Read `docs/.docs-allowlist` and any docs-directory rules file before editing.
2. Eliminate duplicate or paraphrased semantic expressions in repository Markdown documents: state
   each fact, rule, or decision once in its authoritative spot and delete restatements across
   sections or files; cross-reference instead of repeating.
3. Write human-facing docs in the language the user reads while keeping identifiers, paths, and
   established technical terms verbatim. State definitions, choices, and findings directly; put
   specific uncertainties beside the claim they qualify instead of generic hedging.
4. Update allowlisted docs in the same change before code-ready (when using `ship-issue`, as the
   last commit before verification); record a run in `experiments.md` once its results are in.
5. Run the allowlist checker before committing (modes, allowlist format, and hook/CI wiring are in
   [references/check-docs.md](references/check-docs.md)):

   ```bash
   bash <this-skill>/scripts/check-docs.sh docs
   ```
