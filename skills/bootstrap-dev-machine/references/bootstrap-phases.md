# Bootstrap Phases

The normal path is the idempotent installer at `../scripts/bootstrap-dev-machine.sh`. Run it once, inspect its final validation and manual-follow-up summary, and rerun the same command after fixing any reported blocker.

The installer supports a read-only preview:

```bash
bash scripts/bootstrap-dev-machine.sh --dry-run
```

Do not manually replay individual phase commands unless the installer reports an unsupported host or a specific phase failure.

## Inputs

Defaults:

- Python: `BOOTSTRAP_PYTHON_VERSION=3.12`
- Node: `BOOTSTRAP_NODE_VERSION=24`
- nvm installer: `BOOTSTRAP_NVM_VERSION=v0.40.5`
- Conda/Mamba distribution: Miniforge `BOOTSTRAP_MINIFORGE_VERSION=26.3.2-3` at `$HOME/miniforge3`
- Personal skills checkout: `PERSONAL_SKILLS_DIR=$HOME/dev/skills`

Use `--skip-packages`, `--skip-conda`, `--skip-skills`, or `--skip-context7` when those layers are managed externally. Use `--skip-ghostty` on headless hosts or when the terminal is managed externally. Proxy and sing-box configuration are managed outside this installer.

## Automated Phases

The entry script performs these phases in order:

1. Detects apt, dnf, or yum; installs required packages including ripgrep (`rg`) and attempts optional developer utilities.
2. Downloads the pinned Miniforge installer and matching checksum, verifies it, installs `conda` and `mamba` non-interactively, and disables automatic base activation.
3. Installs uv, Python, nvitop, and Weights & Biases.
4. Installs nvm and Node, then sets the requested Node version as default.
5. Installs Codex and Claude Code with their official installers, Pi with npm under nvm, and the Hugging Face CLI; checks `gh`.
6. Installs Oh My Zsh, Powerlevel10k, plugins, the public Linux `.zshrc`, and the shared `~/.p10k.zsh` preset through `install-prompt-config.sh`.
7. Installs Ghostty on apt/dpkg hosts with the documented ghostty-ubuntu installer command when it is missing, then deploys `assets/ghostty-config.ghostty` to the Ghostty configuration path and preserves locally modified files.
8. Installs Oh my tmux from upstream with an XDG configuration link and a create-if-absent local customization file with mouse and right-click menus enabled; existing sessions are kept running.
9. Deploys the Herdr TUI configuration, minimal Antigravity agent (`~/.gemini/config/agents/minimal.md`), Codex minimal profile (`~/.codex/{minimal.config.toml,minimal-instructions.md}`), and Claude Code statusline script per file only when absent (preserving existing files); either creates `~/.claude/settings.json` with `statusLine` when absent or backs up an existing JSON object missing `statusLine` before adding that key.
10. Runs `scripts/install-skills.sh`: installs the `global` and `skillset` skills from `manifests/skills.json` and removes copies the manifest moved elsewhere.
11. Creates `~/.codex/AGENTS.md` from `assets/agents/common.md` when absent, then adds one import of the shared global instructions to `~/.claude/CLAUDE.md` and `~/.gemini/config/AGENTS.md`, preserving existing rules.
12. Runs `check-dev-machine.sh` and prints all remaining manual work together.

Each phase is safe to rerun: existing tools and clones are reused, `.zshrc` and the Ghostty configuration are backed up only when the deployed template differs, and locally edited configurations are preserved for manual merge.

## Intentionally Manual

The script cannot safely automate account or machine-private state:

- GitHub, Hugging Face, Weights & Biases, and Context7 authentication;
- Powerlevel10k prompt changes beyond the deployed `assets/p10k.zsh` template;
- the optional Pi profile and Pi account login; see the [repository README](../../../README.md#set-up-a-developer-machine) for the profile installer;
- private or host-specific handoff additions beyond the public generated baseline.

These items appear once in the final summary rather than interrupting the automated phases.

## Failure Handling

Required-phase failures stop immediately and identify the phase and line. Optional package or account-backed setup failures become warnings so independent phases can finish. An unsupported Ghostty host or a failed terminal installer is also a warning: the configuration is still deployed for a later manual install.

Use the focused references only after a failure:

- `zsh-baseline.md` for shell customization and startup diagnosis.
- `tmux-baseline.md` for configuration paths, conflicts, customization, and safe reload.
- `ghostty-baseline.md` for the terminal installer command, configuration path, supported distributions, and local-change recovery.
