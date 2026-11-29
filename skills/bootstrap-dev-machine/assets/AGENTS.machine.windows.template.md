# System Execution Notes

## Git Worktrees

- By default, create worktrees at `~/worktrees/<repo>/<branch-name>`.

## Python

- Prefer uv for Python execution and dependency management.
- Run project scripts, tests, and tools from the project root with `uv run`, for example `uv run python script.py`, `uv run pytest`, and `uv run ruff check .`.
- In uv-managed projects, use `uv add` for dependencies and `uv sync` to synchronize the environment. Avoid installing project dependencies into a global Python.
- Conda is not installed on this machine; when a project requires Conda/Mamba, ask before installing it.

## Windows Shells

- This is a Windows machine. Agent shell commands may run in Git Bash or PowerShell; check which one before using shell-specific syntax.
- In Git Bash use POSIX paths and `/dev/null`; in PowerShell use `$env:NAME`, not `$NAME`. Do not rely on `cmd.exe` syntax.
- Command-line tools come from Scoop (`~/scoop/shims`) and `~/.local/bin`; install new CLIs with `scoop install`. GUI applications come from winget.
- Do not assume `bash` on PATH is Git Bash; `C:\Windows\System32\bash.exe` belongs to WSL.
- Search files and text with `rg` when available.

## Node

- Follow the project's Node version and package manager. The default Node is on PATH for every shell; when fnm manages it, switch versions with `fnm use <version>`.

## Command Execution

Execute short, one-off commands directly in the shell. For longer or complex scripts, save them to a temporary file before execution.

## Library Docs

- For a CLI, read its `--help` before looking anything up.
- Use the `find-docs` skill only for errors you cannot explain, unfamiliar or version-specific APIs, or designs that depend on library details. Do not look up frameworks you already know for routine work; this overrides the skill's own advice to check docs on every library question.

## Personal Skills

- When a reusable workflow is worth keeping as a personal skill, add it in the skills repository checkout (`~/dev/skills`) and follow its `AGENTS.md`.

## Remote Machines (SSH)

- When managing servers from a local workstation, run Codex locally and execute remote commands through SSH; do not install or run Codex on those servers unless requested.
- Use aliases from `~/.ssh/config`; this file is the source of truth for addresses, users, ports, and keys. Record confirmed training, inference, and robot-client aliases in the local machine notes when needed.
- For remote commands, use `ssh -o BatchMode=yes -o ConnectTimeout=15 <alias> '<command>'`.
- Keep long-running training or inference services in remote `tmux` sessions so they survive SSH disconnections.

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
