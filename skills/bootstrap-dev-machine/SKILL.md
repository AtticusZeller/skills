---
name: bootstrap-dev-machine
description: Configure a Linux workstation/GPU development machine, or a macOS/MacBook workstation with Homebrew. Includes ripgrep, Codex, uv/Python 3.12, Miniforge/conda/mamba, Claude Code, Pi, nvm/Node 24, Context7, shared skills, zsh/tmux, Ghostty, Git/GitHub/Hugging Face tooling, and shared agent instructions. Use when bootstrapping, reproducing, migrating, auditing, or repairing this development environment on a new machine.
disable-model-invocation: true
---

# Bootstrap Dev Machine

## Overview

Use this skill to rebuild the development-machine baseline on Linux or macOS/MacBook. The normal path is one idempotent installer run followed by one review of its validation and manual-follow-up summary. Proxy and sing-box setup are managed outside this skill.

On macOS, read `references/macos-bootstrap.md` and run `bash scripts/bootstrap-dev-machine-macos.sh` (preview with `--dry-run`). This uses Homebrew, `/bin/zsh`, and Mac-specific Ghostty/zsh assets. Never run the Linux bootstrap on a Mac. Add `--set-default-terminal` only when the user requested Ghostty's default-terminal associations.

## Workflow

1. Confirm the host shape: user, shell, package manager, and writable home.
2. Preview once with `bash scripts/bootstrap-dev-machine.sh --dry-run` when the host is unfamiliar or already configured.
3. Run `bash scripts/bootstrap-dev-machine.sh` once. Prefer environment variables or its skip flags over manually replaying phase commands.
4. Inspect the final validation and consolidated manual-follow-up list. Bootstrap installs the Pi coding agent by default on Linux and macOS. The read-only checks report Pi's version or print an install hint.
5. Read `references/bootstrap-phases.md` only for inputs, phase boundaries, or a failed phase. Read the focused zsh, tmux, or Ghostty reference only when that subsystem needs diagnosis or customization.

## Doctor

From the repository root run `bash skills/bootstrap-dev-machine/scripts/doctor.sh`. From the installed skill directory run `bash scripts/doctor.sh`. It locates the checkout via the skillset lockfile.

1. Show the user the report. Relay the printed install commands for missing tools or skills; do not install them unprompted. `EXTRA` is informational only.
2. For `claude-agents` or `antigravity-agents` drift, relay the report's manual repair note. For other `DRIFT` or `STALE` items, show `doctor.sh --diff <id>` and ask the user to choose a supported direction for that item (repo → machine, or machine → repo where allowed), or keep it and add it to the ignore list (`doctor.sh --ignore <id>`).
3. Exact-match items (listed in the table below) sync with `doctor.sh --sync <id> --to local` (backing up an existing local target first) or `--to repo` (no backup; `statusline-setting` is local-only because it comes from `scripts/install-claude-statusline.sh`), then recheck.
   - Merge only selected lines for `ghostty`, `tmux-local`, `zshrc`, `codex-agents`, or a Herdr config with private machine rules. Do not sync private host aliases back to the public template.
   - From the repo root, refresh one stale personal skill with `bash scripts/install-skills.sh --skill <name>`. Use full installation to remove relocated copies.
4. Repo changes follow the repository's `AGENTS.md`: validate, then commit and push only after the user confirms.

| Items | Rule |
| --- | --- |
| `statusline-script`, `statusline-setting`, `herdr`, `antigravity-minimal-agent`, `codex-minimal-profile`, `codex-minimal-instructions`, `p10k` | Exact match. `statusline-setting` also accepts the herdr web UI (Ovis) wrapper script when it runs the installer command unchanged. |
| `ghostty`, `zshrc` | The repo's non-comment lines must be the start of the local file; extra lines after them are fine. On macOS the Mac assets and the Application Support Ghostty path are compared. |
| `tmux-local` | The repo's defaults block must appear in order somewhere in the file, since the upstream part is not repo-owned. |
| `codex-agents` | Every `##` section of the rendered template must appear unchanged; extra local sections are allowed anywhere. Blocks other tools manage between `<!-- NAME begin -->` and `<!-- NAME end -->` are left out. |
| `claude-agents`, `antigravity-agents` | Read-only: `~/.claude/CLAUDE.md` and `~/.gemini/config/AGENTS.md` must import `~/.codex/AGENTS.md` without repeating its tool-managed blocks. |

## Rules

- Do not write tokens, PATs, SSH keys, private subscriptions, node credentials, or API keys into docs or scripts.
- Prefer official installers or official release artifacts. If a mirror fails with 403 or stale packages, override it explicitly rather than debugging the wrong layer.
- Keep `~/.codex/AGENTS.md` focused on execution defaults, configuration paths, host-specific operational notes, and the shared `Execution Guardrails` and `Language and Writing Style` sections in the machine templates. Keep installation walkthroughs and validation commands in scripts; do not add generic collaboration rules or duplicate unrelated Skill instructions.
- The shared machine template's `Remote Machines (SSH)` section points to the `remote-machines` skill. Host facts belong in its local registry `~/.config/remote-machines/machines/`; keep machine-private connection details out of the public templates.
- Let `scripts/install-machine-handoff.sh` create `~/.codex/AGENTS.md` from `assets/agents/`. Never recreate or summarize those templates manually; preserve an existing file unchanged. When a template section changes, the installer does not touch an existing file: replace that section by hand after a backup, keep tool-managed blocks such as `<!-- herdr-chat:subagents begin -->` … `end` intact, and confirm with `scripts/doctor.sh`. No `~/README.md` is generated.
- The installer creates `~/.codex/AGENTS.md` only when absent and adds one import each to `~/.claude/CLAUDE.md` and `~/.gemini/config/AGENTS.md`, preserving existing rules. All tools share the Codex global file. Do not hardcode a workstation username. Restart Claude Code after setup and inspect `/memory` to confirm loading.
- Keep executable setup logic in `scripts/` or `assets/`; Markdown should explain inputs, boundaries, and recovery rather than duplicate command sequences.
- Deploy the [Herdr TUI preset](assets/herdr-config.toml) only when no config exists. It uses a two-line Agents sidebar with color-coded agent names and symbol status indicators, and turns toasts off. It does not install Herdr or register machines.
- Start interactive tmux servers from a real terminal. For missing application colours, inspect inherited `NO_COLOR`, `TERM`, and `COLORTERM` using `references/tmux-baseline.md`; preserve intentional colour preferences.
- Deploy the Ghostty configuration from `assets/ghostty-config.ghostty`; install Ghostty on apt/dpkg hosts with the documented ghostty-ubuntu installer command only when it is absent. Preserve locally edited configurations and treat unsupported hosts or installer failures as warnings, not blockers.

## Resources

- `scripts/bootstrap-dev-machine.sh`: idempotent one-shot Linux installer and primary entry point.
- `scripts/bootstrap-dev-machine-macos.sh` and `scripts/check-dev-machine-macos.sh`: Homebrew-based MacBook installer and read-only checker.
- `scripts/install-macos-config.py`: deterministic Mac zsh/Ghostty asset deployer with backups and local-edit preservation.
- `scripts/install-prompt-config.sh` and `scripts/test-prompt-config.sh`: shared Powerlevel10k preset deployment (used by both Linux and macOS bootstraps) and fidelity/preservation checks; existing personal prompts are preserved.
- `scripts/set-default-terminal-macos.swift`: explicit opt-in default application associations; `--check` verifies without changing them.
- `scripts/test-macos-bootstrap.sh`: Mac asset deployment, idempotency, backup, local-edit, and handoff regression checks.
- `scripts/check-dev-machine.sh`: read-only validation script used by the Linux installer.
- `scripts/doctor.sh` and `scripts/test-doctor.sh`: machine-vs-repo drift report with `--diff`, `--sync` and `--ignore` (Linux and macOS, detected via `uname`; on macOS it re-runs itself under Homebrew bash 4+), plus its regression checks.
- `scripts/install-claude-statusline.sh` and `scripts/test-claude-statusline.sh`: install `assets/claude-statusline.sh` as `~/.claude/statusline-command.sh` when absent and add a missing `statusLine` key to `settings.json` after a backup; honours `CLAUDE_CONFIG_DIR` and needs `jq`. Both bootstraps call it. The statusline prefers Homebrew bash when started by macOS bash 3.2 and falls back to `en_US.UTF-8` where `C.UTF-8` is missing.
- `scripts/install-pi-config.sh` and `scripts/test-pi-config.sh`: opt-in Pi profile from `assets/pi/`. Use `--dry-run` to preview. Honours `PI_CODING_AGENT_DIR`, needs `jq`, preserves local values, and fills missing defaults in `settings.json` and `models.json` after a backup.
- `scripts/install-tmux-baseline.sh`: idempotent Oh my tmux installer; run it directly for a tmux-only repair. Keeps local customizations and never stops sessions.
- `scripts/install-ghostty-terminal.sh`: idempotent Ghostty installer and config deployer; supports `--target-home`, `--skip-install`, and `--dry-run`, and preserves locally edited configs.
- `scripts/install-machine-handoff.sh`: deterministic installer for the shared Codex/Claude/Antigravity global instructions; supports `--target-home`, `--platform`, and `--dry-run` for focused configuration.
- `references/bootstrap-phases.md`: Linux installer inputs, automated phases, manual boundaries, and failure handling.
- `references/macos-bootstrap.md`: MacBook inputs, tools, shell configuration, default terminal, and recovery.
- `references/zsh-baseline.md`: resulting shell state and focused startup diagnosis.
- `references/tmux-baseline.md`: Oh my tmux paths, customization, and session-preserving reload.
- `references/ghostty-baseline.md`: Ghostty installer command, supported distributions, configuration path, and local-change recovery.
- `assets/zshrc.linux`: Linux workstation `.zshrc` template (optional Linuxbrew, pnpm, bun, Go, CUDA, TensorRT; uv, conda/mamba, NVM; `.venv` auto-activation on `cd`; sources `~/.zshrc.local` last).
- `assets/zshrc.macos` and `assets/ghostty-config.macos.ghostty`: Mac-specific shell and terminal templates.
- `assets/p10k.zsh`: exported Ubuntu Powerlevel10k preset (lean, two lines, left frame, transient prompt, Nerd Font v3), reused on Linux and Mac as `~/.p10k.zsh` without the wizard.
- `assets/tmux-defaults.conf`: mouse support and right-click menus enabled on fresh tmux installations.
- `assets/ghostty-config.ghostty`: Ghostty 1.3+ configuration template deployed to `$XDG_CONFIG_HOME/ghostty/config.ghostty`.
- `assets/agents/{common,macos}.md`: composable shared and macOS-specific global instruction fragments assembled by `install-machine-handoff.sh`.
- `assets/antigravity/minimal.md` (`scripts/install-antigravity-agent.sh` → `~/.gemini/config/agents/minimal.md`) and `assets/codex/{minimal.config.toml,minimal-instructions.md}` (`scripts/install-codex-profile.sh` → `~/.codex/`): minimal profiles deployed per file only when absent.

## Completion Criteria

The machine is ready when the user can run `rg`, `mamba --version`, start the configured zsh, Ghostty, and Oh my tmux baselines without errors, run Codex, Claude Code, and Pi, use Node 24 through nvm, use uv Python 3.12, manage environments with `conda` and `mamba`, and read `~/.codex/AGENTS.md`. Claude Code and Antigravity must import the shared global instructions from `~/.claude/CLAUDE.md` and `~/.gemini/config/AGENTS.md`.
