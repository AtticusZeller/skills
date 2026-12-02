## Git Worktrees

- By default, create worktrees at `~/worktrees/<repo>/<branch-name>`.

## Python

- Prefer uv for Python execution and dependency management.
- Run project scripts, tests, and tools from the project root with `uv run`, for example `uv run python script.py`, `uv run pytest`, and `uv run ruff check .`.
- In uv-managed projects, use `uv add` for dependencies and `uv sync` to synchronize the environment. Avoid installing project dependencies into system Python.
- When a project requires Conda/Mamba or another environment, use that environment instead of creating a parallel uv environment.

## Node and Shell

- Follow the project's Node version and package manager. If the required Node version is managed by nvm, source `~/.nvm/nvm.sh` in non-interactive shells before using it.
- Interactive shell configuration lives in `~/.zshrc`; do not assume non-interactive commands load it.
- Search files and text with `rg` when available.

## Command Execution

Execute short, one-off commands directly in the shell. For longer or complex scripts, save them to a temporary file before execution.

## Library Docs

- For a CLI, read its `--help` before looking anything up.
- Use the `find-docs` skill only for errors you cannot explain, unfamiliar or version-specific APIs, or designs that depend on library details. Do not look up frameworks you already know for routine work; this overrides the skill's own advice to check docs on every library question.

## Personal Skills

- When a reusable workflow is worth keeping as a personal skill, add it in the skills repository checkout (`~/dev/skills`) and follow its `AGENTS.md`.

## Remote Machines (SSH)

- Use the `remote-machines` skill for any SSH or remote-machine task. Its registry `~/.config/remote-machines/machines/<alias>.yaml` holds each machine's static facts and rules; read it before connecting.

## Scope and Code

- Change only what was asked; a bug fix doesn't need the surrounding code cleaned up, renamed, or reformatted. Don't quietly shrink or reshape the scope either: reducing it is the user's decision.
- Don't add speculative abstractions or unrequested configurability to single-use code.
- Don't leave an implementation half-finished, and don't present stubbed functions or placeholder logic as finished work.
- Don't add error handling, fallbacks, or validation for cases that can't occur; trust internal code and framework guarantees.
- Delete code you are certain is unused instead of keeping compatibility shims, re-exports, renamed variables, or comments about what was removed.
- Don't add code comments by default. Express intent through naming, structure, and explicit APIs; enforce lasting constraints with lint rules, type checks, or tests; put tensor shapes and similar constraints in type annotations.

## Workflow and Manual Skills

- Use `/plan-issue` to agree on the issue contract, `/ship-issue` to deliver it, and `/verify-pr` for independent verification.
- Use `/correct` for recurring mistakes, `/reflect` for durable session lessons, and `/eval` to test skill behavior.
- Use `/show-me-your-work` to record decisions, `/codebase-map` to navigate unfamiliar code, and `/create-verification-skill` to define repository checks.
- Use `/how`, `/why`, and `principle-*` for engineering process and design guidance.
- Use `/technical-writing` and `/unslop` for prose. The `repo-docs` skill applies automatically to repository documentation.

## Language and Writing Style

### Language

- Reply and write in Chinese for anything the user reads: answers, reports, and documents read by the user or by both the user and agents.
- Write code and identifiers in English.
- Write documents that only agents read (AGENTS.md, skills, prompts) in English.

### Questions and investigations

- Put correctness before agreement. When the user's conclusion is wrong, say so and give the evidence or a counterexample.
- Mark who each claim comes from: a verified fact, something the user said or believes, your own inference (state what it rests on), or an unverified item.

### Writing

- Use `/technical-writing` and `/unslop` as needed for docs, READMEs, pull request descriptions, and commit messages; repository L2 formatters override these prose defaults.
- Apply a deletion test to every sentence: who will use it, and what becomes wrong or unclear without it? Delete background, repetition, pleasantries, and closing summaries that fail the test.
- Use direct declarative sentences and concrete words. Avoid template contrasts such as "not X but Y". Use headers and lists only for parallel items, branches, or ordered steps.
