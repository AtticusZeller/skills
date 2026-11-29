# Bootstrap Phases

The normal path is the idempotent installer at `../scripts/bootstrap-dev-machine.sh`. Run it once, inspect its final validation and manual-follow-up summary, and rerun the same command after fixing any reported blocker.

The installer supports a read-only preview:

```bash
bash scripts/bootstrap-dev-machine.sh --dry-run
```

Do not manually replay individual phase commands unless the installer reports an unsupported host or a specific phase failure.

## Inputs

The defaults match the DSW/container baseline:

- Proxy: `PROXY_URL=http://127.0.0.1:7890`
- Python: `BOOTSTRAP_PYTHON_VERSION=3.12`
- Node: `BOOTSTRAP_NODE_VERSION=24`
- nvm installer: `BOOTSTRAP_NVM_VERSION=v0.40.5`
- Conda/Mamba distribution: Miniforge `BOOTSTRAP_MINIFORGE_VERSION=26.3.2-3` at `$HOME/miniforge3`
- Personal skills checkout: `PERSONAL_SKILLS_DIR=$HOME/dev/skills`

Use `--no-proxy` only when the host has direct network access. Use `--skip-packages`, `--skip-conda`, `--skip-skills`, or `--skip-context7` when those layers are managed externally. Use `--skip-ghostty` on headless hosts or when the terminal is managed externally. On Alibaba Cloud DSW, add `--enable-dsw-persistent-prompt` to back up and append the OSS persistence convention to `~/.codex/AGENTS.md` exactly once.

## Automated Phases

The entry script performs these phases in order:

1. Exports lower- and upper-case proxy variables and aligns Git proxy settings.
2. Detects apt, dnf, or yum; installs required packages including ripgrep (`rg`) and attempts optional developer utilities.
3. Downloads the pinned Miniforge installer and matching checksum, verifies it, installs `conda` and `mamba` non-interactively, initializes their zsh hooks, and disables automatic base activation.
4. Installs uv, Python, sing-box-cli, nvitop, and Weights & Biases.
5. Installs nvm and Node, then sets the requested Node version as default.
6. Installs Codex and Claude Code with their official installers, Pi with npm under nvm, and the Hugging Face CLI; checks other developer CLIs.
7. Installs Oh My Zsh, Powerlevel10k, plugins, and the public server `.zshrc`.
8. Installs Ghostty on apt/dpkg hosts with the documented ghostty-ubuntu installer command when it is missing, then deploys `assets/ghostty-config.ghostty` to the Ghostty configuration path and preserves locally modified files.
9. Installs Oh my tmux from upstream with an XDG configuration link and a create-if-absent local customization file with mouse and right-click menus enabled; existing sessions are kept running.
10. Deploys the Herdr TUI configuration and the Claude Code statusline when absent; adds the `statusLine` key to an existing `~/.claude/settings.json` only when it is missing, after a backup.
11. Runs `scripts/install-skills.sh`: installs the `global` and `skillset` skills from `manifests/skills.json` and removes copies the manifest moved elsewhere.
12. Creates `~/.codex/AGENTS.md` from the bundled template when absent, then adds one import of the shared global instructions to `~/.claude/CLAUDE.md`, preserving existing rules.
13. When explicitly enabled, backs up and appends the Alibaba Cloud DSW OSS persistence prompt to `~/.codex/AGENTS.md`.
14. Runs `check-dev-machine.sh` and prints all remaining manual work together.

Each phase is safe to rerun: existing tools and clones are reused, `.zshrc` and the Ghostty configuration are backed up only when the deployed template differs, and locally edited Ghostty configurations are preserved for manual merge.

## Intentionally Manual

The script cannot safely automate account or machine-private state:

- sing-box subscription/configuration content;
- GitHub, Hugging Face, Weights & Biases, and Context7 authentication;
- Powerlevel10k prompt changes beyond the deployed `assets/p10k.zsh` template;
- the optional Pi profile and Pi account login; see the [repository README](../../../README.md#install) for the profile installer;
- private or host-specific handoff additions beyond the public generated baseline;
- cc-switch installation when no supported system package is available.

These items appear once in the final summary rather than interrupting the automated phases.

## Failure Handling

Required-phase failures stop immediately and identify the phase and line. Optional package or account-backed setup failures become warnings so independent phases can finish. An unsupported Ghostty host or a failed terminal installer is also a warning: the configuration is still deployed for a later manual install.

Use the focused references only after a failure:

- `zsh-baseline.md` for shell customization and startup diagnosis.
- `tmux-baseline.md` for configuration paths, conflicts, customization, and safe reload.
- `ghostty-baseline.md` for the terminal installer command, configuration path, supported distributions, and local-change recovery.
