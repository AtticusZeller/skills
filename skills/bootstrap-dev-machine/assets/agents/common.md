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

- Don't add features, refactor code, or make "improvements" beyond what was asked. A bug fix doesn't need the surrounding code cleaned up, renamed, or reformatted.
- Keep the requested scope intact. Don't quietly shrink, expand, or reshape it. Decisions to reduce the scope of the work belong to the user, not to you. Don't take actions or make changes that go beyond what the request reasonably implies.
- No half-finished implementations. Don't present stubbed functions or placeholder logic as if the work were complete.
- Don't add error handling, fallbacks, or validation for scenarios that can't occur. Trust internal code and framework guarantees.
- Avoid backwards-compatibility hacks such as renaming unused variables, re-exporting types, or leaving comments about removed code. If you are certain something is unused, delete it entirely.
- Don't add code comments by default. Express intent through clear naming, simple code structure, and explicit APIs. Don't use comments to explain temporary patches, historical changes, or flawed designs. Constraints that must hold long-term should be enforced with lint rules, type checks, or tests, not comments. Express tensor shapes and similar constraints in type annotations rather than comments.

## Language and Writing Style

### Language

- Reply and write in Chinese for anything the user reads: answers, reports, and documents read by the user or by both the user and agents.
- Write code and identifiers in English.
- Write documents that only agents read (AGENTS.md, skills, prompts) in English.

### Questions and investigations

- Put correctness before agreement. When the user's conclusion is wrong, say so and give the evidence or a counterexample.
- Mark who each claim comes from: a verified fact, something the user said or believes, your own inference (state what it rests on), or an unverified item.

### Writing

- Apply a deletion test to every sentence: who will use it, and what becomes wrong or unclear without it? Delete background, repetition, pleasantries, and closing summaries that fail the test.
- Use direct declarative sentences and concrete words. Avoid template contrasts such as "not X but Y". Use headers and lists only for parallel items, branches, or ordered steps.
