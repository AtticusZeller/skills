---
name: repo-docs
description: Rules for documentation stored in a repository. Docs hold only knowledge that code and git cannot reproduce (method specs, experiment results and who concluded what); plans, discussion, corrections and change summaries go to GitHub issues and pull requests. Use whenever you are about to create, rename, or edit a documentation file in a repository (docs/, *-spec.md, experiments.md, notes, plans, logs, overviews), record an experiment result, or set up the docs allowlist check.
---

# Repo Docs

Anything code, configuration, tests, or git history can determine has one source of truth: the
code. A repository doc that restates it is a second source that drifts. Repository docs keep only
knowledge nothing else can reproduce, and for that knowledge the doc is the single source of truth.

## What a repository doc may hold

| Doc | Holds | Contract |
|---|---|---|
| `<topic>-spec.md` | Method definitions, formulas, implementation and reproduction choices, and the reason for each | [references/spec-contract.md](references/spec-contract.md) |
| `experiments.md` | Who ran what under which configuration, what numbers came out, and whose conclusion each judgment is | [references/experiments-contract.md](references/experiments-contract.md) |
| figures | Images that a spec or experiment record links | Stored beside the doc that links them |

A repository's allowlist (`docs/.docs-allowlist`) is authoritative for that repository and may add
types such as an agent rules file. Without an allowlist, use the table above.

Every judgment in a spec or experiment record that is not a direct measurement carries its source:
[references/judgment-attribution.md](references/judgment-attribution.md).

## Where everything else goes

- Plans, task lists, proposals, open questions, discussion, and corrections: a GitHub issue and its
  comments (`gh issue create -R <owner>/<repo>`, `gh issue comment <n> -R <owner>/<repo>`).
  Open the issue in the repository whose code the work changes, which may differ from the one
  holding the docs (for example a method submodule). Work that changes several repositories gets
  one issue per repository, each linking the others. Always pass `-R` so `gh` does not pick the
  repository of the current directory.
- What changed and how it was verified: the pull request description and commit messages.
- Code maps, directory trees, module or function inventories: read the code; generate a map outside
  the repository (for example under `/tmp`) when one is needed, and do not commit it.
- Reusable commands: an executable script, task-runner target, or test in the repository.
- Terminal output, run transcripts, and debugging history: nowhere durable; summarize the result in
  the issue, the pull request, or the experiment record that needs it.

## Before writing a doc

1. Read the repository's allowlist and any rules file in the docs directory.
2. For each fact you are about to write, ask whether reading the code or running a command reveals
   it. If it does, leave it out or point at the code.
3. Put process content (plan, discussion, change summary) on GitHub instead of a file.
4. Write the spec or experiment record by its contract. Update a spec in the same change that alters
   the method; record a run in `experiments.md` when its results are in.
5. Run the checker before committing:

   ```bash
   bash <this-skill>/scripts/check-docs.sh docs
   ```

The checker's scan and index (`--staged`) modes, the allowlist format, and pre-commit or CI wiring
are in
[references/check-docs.md](references/check-docs.md).

Write human-facing docs in the language the user reads; keep identifiers, paths, and established
technical terms in their original form. State definitions, choices, and findings directly; put a
specific uncertainty beside the claim it qualifies instead of generic caution throughout.
