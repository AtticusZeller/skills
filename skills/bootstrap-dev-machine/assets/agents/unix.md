## Python

- Prefer uv for Python execution and dependency management.
- Run project scripts, tests, and tools from the project root with `uv run`, for example `uv run python script.py`, `uv run pytest`, and `uv run ruff check .`.
- In uv-managed projects, use `uv add` for dependencies and `uv sync` to synchronize the environment. Avoid installing project dependencies into system Python.
- When a project requires Conda/Mamba or another environment, use that environment instead of creating a parallel uv environment.

## Node and Shell

- Follow the project's Node version and package manager. If the required Node version is managed by nvm, source `~/.nvm/nvm.sh` in non-interactive shells before using it.
- Interactive shell configuration lives in `~/.zshrc`; do not assume non-interactive commands load it.
- Search files and text with `rg` when available.

## Remote Machines (SSH)

- Use the `remote-machines` skill for any SSH or remote-machine task. Its registry `~/.config/remote-machines/machines/<alias>.yaml` holds each machine's static facts and rules; read it before connecting.
- Name `~/.ssh/config` hosts `<org>-<role>-<id>` (e.g. `acme-train-01`, `lab-4090`, `me-vps`) and group them by org with a comment saying how each group is reachable.
