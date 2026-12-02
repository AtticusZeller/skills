# AtticusZeller Skills

Personal agent skills and bootstrap helpers for development machines.

## Skill Scopes

[`manifests/skills.json`](manifests/skills.json) lists every personal and third-party skill and gives each one a scope:

| Scope | Installed to | How it is used |
|---|---|---|
| `global` | `~/.agents/skills` (Codex, Pi), `~/.claude/skills` (Claude Code) and `~/.gemini/config/skills` (Antigravity, the `agy` config directory) | Available in every session |
| `skillset` | `~/skillsets/<group>/.agents/skills` and `.claude/skills`; set `SKILLSETS_DIR` to move the root | Start the agent inside `~/skillsets/<group>` for tasks that need no code repository |
| `bundle` | Nowhere by default | `scripts/install-bundle.sh` installs it into a specific repository, which commits the skills and its `skills-lock.json` |

Skills that `source: external-managed` marks are installed and updated by other tools (Orca, Context7) and only tracked here; the install scripts and doctor skip them, so each skill has one installer.

Personal skills that should run only on request are manual-only: `SKILL.md` sets `disable-model-invocation: true` (Claude Code, Pi, Antigravity) and `agents/openai.yaml` sets `policy.allow_implicit_invocation: false` (Codex). Their descriptions stay out of the model context; call them with `/name` or `$name`. Third-party skills keep their upstream frontmatter.

Install everything that is `global` or `skillset` from a checkout:

```bash
git clone https://github.com/AtticusZeller/skills.git ~/dev/skills
bash ~/dev/skills/scripts/install-skills.sh --dry-run
bash ~/dev/skills/scripts/install-skills.sh
```

The script also removes global copies of skills whose scope is not `global`, and skillset copies that are no longer in their group.

Pi loads project skills (skillsets and bundles) only after project trust: accept its prompt or run `/trust` once per directory, or start it with `pi -a`. Claude Code, Codex and Antigravity (`.agents/skills`) load them without a prompt.

Install bundles into a repository (default: the current directory) or an empty directory:

```bash
bash ~/dev/skills/scripts/install-bundle.sh --list
bash ~/dev/skills/scripts/install-bundle.sh ml --target ~/dev/my-model
```

The repository then holds `.agents/skills`, `.claude/skills` and `skills-lock.json`; commit them, and `npx skills install` restores them elsewhere. Personal skills in a bundle come from `AtticusZeller/skills`, so the lock file works on any machine.

## Install

List available personal skills:

```bash
npx skills add AtticusZeller/skills --list --full-depth
```

On a fresh machine, install the development-machine bootstrap skill into the `machine` skillset:

```bash
mkdir -p ~/skillsets/machine && cd ~/skillsets/machine &&
  npx skills add AtticusZeller/skills --skill bootstrap-dev-machine -a codex -a claude-code -a pi -a antigravity -y --full-depth
```

This skill provides an idempotent one-shot installer for the full machine baseline, including shared agent instructions, a Linux workstation `.zshrc`, ripgrep (`rg`) for agent-friendly code and document search, Oh My Zsh, Powerlevel10k, shell plugins, Oh my tmux, a Ghostty terminal baseline, a [Herdr TUI preset](skills/bootstrap-dev-machine/assets/herdr-config.toml), a Claude Code statusline, CUDA, uv, Miniforge/conda/mamba, and NVM.

Global agent instructions live in `~/.codex/AGENTS.md`; `~/.claude/CLAUDE.md` imports that file with `@../.codex/AGENTS.md`. The installer creates the global file only when absent and preserves existing rules.

After installing Pi, optionally apply the portable Pi profile from the checkout. The profile includes an append prompt, `tokyo-footer`, compact Bash display, and settings with npm package references. The installer requires Bash and `jq`:

```bash
bash skills/bootstrap-dev-machine/scripts/install-pi-config.sh --dry-run
bash skills/bootstrap-dev-machine/scripts/install-pi-config.sh
```

This preserves existing files and settings (including package lists), backs up `settings.json` before filling missing defaults, and links Pi to shared Codex instructions if available. Restart Pi or run `/reload` to load the profile. Pi resolves configured packages on startup; log in separately. The footer's quota display needs a locally authenticated Codex CLI. Credentials, sessions, caches, Orca-managed extensions, and separately managed Trail of Bits hooks are excluded.

On macOS / MacBook, use the Homebrew variant, including Mac-specific zsh and
Ghostty settings, nvm/Node, uv/Python, Miniforge, and Oh my tmux. Linux CUDA
setup is skipped. Add `--set-default-terminal` only when requesting
Ghostty's executable and `.command` associations:

```bash
bash "$HOME/skillsets/machine/.agents/skills/bootstrap-dev-machine/scripts/bootstrap-dev-machine-macos.sh" --dry-run
bash "$HOME/skillsets/machine/.agents/skills/bootstrap-dev-machine/scripts/bootstrap-dev-machine-macos.sh"
```

On a configured Linux or macOS machine, `doctor.sh` reports which packages, configs, and skills (each checked at the location its manifest scope gives) differ from this repository. It is read-only unless you pass `--sync` or `--ignore`:

```bash
bash ~/dev/skills/skills/bootstrap-dev-machine/scripts/doctor.sh
```

Install the issue-driven workflow skills globally (manual-only: `/plan-issue`, `/ship-issue`, `/verify-pr`):

```bash
npx skills add AtticusZeller/skills --skill plan-issue --skill ship-issue --skill verify-pr -g -a codex -a claude-code -a pi -a antigravity -y --full-depth
```

These three skills split feature and bug-fix delivery into separate roles with GitHub hand-off
artifacts using only `git`, `gh`, and `jq`: `/plan-issue` (Coordinator) investigates the code,
writes a contract issue with L1–L5 verification items, and waits for human `[CONFIRMED]`
(with `scripts/issue-status.sh` to inspect hand-off state); `/ship-issue` (Owner, 1 issue = 1
owner = 1 PR) creates or reuses branch `issue-<N>` and `~/worktrees/<repo>/issue-<N>` via
`scripts/start-task.sh` without editing the issue body, runs repository gates, updates the PR with
head-SHA evidence, and babysits CI; `/verify-pr` (Independent Verifier, never the PR
author) re-runs L2/L3 verification, checks rebase patch identity via `scripts/patch-id.sh`, and
posts a machine-readable `PASS`, `PASS+NOTES`, or `FAIL` verdict for human merge.

Install the skill evaluation skill globally (manual-only: `/eval`):

```bash
npx skills add AtticusZeller/skills --skill eval -g -a codex -a claude-code -a pi -a antigravity -y --full-depth
```

This skill verifies a new or changed skill in an isolated live sandbox before
merging. `scripts/prepare-eval.sh` mounts only the candidate skill outside the
repository (with `--blind` leak-word checks for optional Tier 2 A/B
comparisons), and `scripts/inspect-transcript.py` audits Antigravity, Claude
Code, Codex, and Pi transcripts to verify which files and scripts actually ran.

Install the decision-trail and audit skill globally (manual-only: `/show-me-your-work`):

```bash
npx skills add AtticusZeller/skills --skill show-me-your-work -g -a codex -a claude-code -a pi -a antigravity -y --full-depth
```

This skill maintains an append-only TSV decision trail (`$(git rev-parse --absolute-git-dir)/decisions.tsv` inside git repositories, `decisions.tsv` outside git, or `.audit/<slug>.tsv`)
via `scripts/log.sh`, audits the trail against the active run's transcript across Claude Code,
Codex, Pi, and Antigravity, and runs a cross-model review to produce an `Attention` section for
handoffs and pull request descriptions. `scripts/test-log.sh` verifies header creation, cell
sanitization, formula-prefix escaping, and argument validation.

Install the remote machines skill globally:

```bash
npx skills add AtticusZeller/skills --skill remote-machines -g -a codex -a claude-code -a pi -a antigravity -y --full-depth
```

This skill treats every SSH host as an object. Static facts (hardware, tools, repos, envs,
directories, sharing rules, risk level) live in a private local registry
`~/.config/remote-machines/machines/<alias>.yaml`, which is never part of this repository. A single
local CLI (`scripts/remote`) handles all operations over SSH using only `uv`: `probe` collects live
state read-only, `run` executes foreground commands with the registered workdir and envs, `job`
manages owner-tagged tmux background jobs, `git` ships local commits to your own work copy on a
shared server without pushing to GitHub first, and `bootstrap` drafts registry YAML from
`~/.ssh/config` plus one read-only probe per host.

Work copies live at `~/worktrees/<owner>/<repo>/<task>` unless the registry sets `work_root`.
When `run` or `job` uses one, it puts the repo's registered source dirs first on `PYTHONPATH`, so an
editable install of the shared checkout cannot load in place of your code.
`scripts/test-remote-machines.sh` checks registry merging and command composition without SSH.

Install the repository documentation skill globally:

```bash
npx skills add AtticusZeller/skills --skill repo-docs -g -a codex -a claude-code -a pi -a antigravity -y --full-depth
```

This skill keeps repository docs to knowledge that code and git cannot reproduce: `<topic>-spec.md`
method specs and `experiments.md` run records, with every non-measured judgment attributed to the
human or the agent. Plans, discussion and change summaries go to GitHub issues and pull requests.
`scripts/check-docs.sh` fails when a docs directory holds a file outside the repository's
`docs/.docs-allowlist`; copy it into a repository and run it from pre-commit or CI.

Install the codebase map skill globally (manual-only: `/codebase-map`):

```bash
npx skills add AtticusZeller/skills --skill codebase-map -g -a codex -a claude-code -a pi -a antigravity -y --full-depth
```

This skill writes a one-off map of a repository (overview diagram, entry-point table, annotated file
trees, module interaction diagrams) to `/tmp/codebase-map/<repo>-<commit>.md`, headed by the commit
it describes. `scripts/codebase-map target` exports that commit's blobs outside the repository and
initializes the map from `assets/map.template.md` when absent (without overwriting an existing file);
`check` rejects a map inside the repository, a mismatched snapshot commit, or Mermaid syntax and
edge-limit defects, and lists paths that match no tracked file; `render-html` turns the exported
Mermaid JSON into a standalone HTML preview from `assets/preview.template.html` for browser visual
inspection. The map is never committed; generate a new one when the code changes. Use `/how` for a
single "how does X work" question.

Three manual-only global skills are adapted from [pstack](https://github.com/cursor/plugins/tree/main/pstack) (MIT): `/correct` turns repeated agent mistakes into a guardrail issue (`plan-issue` -> `ship-issue` -> `verify-pr`) that stops each class at the strongest layer; `/reflect` distils durable lessons from the current conversation into skill sources through a draft pull request; `/create-verification-skill` generates a repository's `verify-<repo>` skill in `.agents/skills` (discovered natively by Codex, Pi and Antigravity) with a `.claude/skills` symlink for Claude Code.

These examples name the target agents explicitly. PromptScript supports project-level skills only, so do not use `-g` with `-a promptscript`.

## Update Installed Skills

After `git pull` in the checkout, rerun the installer; it reinstalls personal skills from the checkout and applies scope changes:

```bash
bash ~/dev/skills/scripts/install-skills.sh
```

Refresh global third-party skills from their recorded sources with `npx skills update -g`, and a bundle repository's skills with `npx skills update -p` inside it.

## Third-Party Skills

Third-party skills are referenced, not vendored, through `manifests/skills.json`; `scripts/install-skills.sh` installs the `global` ones with `npx skills add <repo> --skill <skill> -g -a codex -a claude-code -a pi -a antigravity -y`, and the `ml` bundle holds `hf-cli` and `wandb-primary`.

The [no-comments](https://github.com/AtticusZeller/no-comments) repository provides `clean-comments`, which cleans up existing code comments and docstrings. It needs `uv` on the machine and runs the `no-comments` CLI of the same release through `uvx`, so no separate CLI install is needed.

The [pstack](https://github.com/cursor/plugins/tree/main/pstack) collection (`cursor/plugins`) provides `how`, `why`, `unslop`, `technical-writing`, and four principle skills installed directly from upstream as `global` skills: `principle-fix-root-causes`, `principle-boundary-discipline`, `principle-test-behavior-not-implementation`, and `principle-encode-lessons-in-structure`.

The Skills CLI uses the shared `~/.agents/skills` directory for Codex and Pi; Claude Code gets links in `~/.claude/skills`, and Antigravity gets links in `~/.gemini/config/skills`. The explicit agent flags limit the requested installation targets, but shared skills may also appear in listings for other agents that consume the universal directory, such as GitHub Copilot.

For Context7, it also runs `scripts/setup-context7.sh`. The script runs `npx ctx7 setup --cli --claude --codex -y`, then removes the rules that setup writes: the block it appends to `~/.codex/AGENTS.md` and `~/.claude/rules/context7.md`. The `find-docs` skill carries the same instructions, and the shared `AGENTS.md` says when to use it. Run the script instead of `ctx7 setup` directly:

```bash
bash ~/dev/skills/scripts/setup-context7.sh
```

If Context7 requires authentication, complete its login flow; no token is stored in this repository.

## OfficeCLI

[OfficeCLI](https://github.com/iOfficeAI/OfficeCLI) is intentionally **not** part
of the manifest or `scripts/install-skills.sh`. It ships its own installer
that places the binary and the `officecli` skill together, so the Skills CLI path
would only duplicate it. Install it directly from upstream:

```bash
curl -fsSL https://d.officecli.ai/install.sh | bash
```

Then run the upstream one-step setup, which copies the binary onto `PATH` and
registers the skill with every AI coding agent it detects:

```bash
officecli install                      # binary + skills + MCP for all detected agents
officecli install claude               # or target one agent
officecli skills install               # skills only, no MCP
```

Agents can also read the skill body directly from `https://officecli.ai/SKILL.md`
when the binary is missing.

## Repository Maintenance

Validate before committing:

```bash
bash scripts/validate-skills.sh
npx skills add . --list --full-depth
bash scripts/install-skills.sh --dry-run
```

Publish updates:

```bash
git status --short
git add .
git commit -m "Update personal skills"
git push
```

## Safety

Do not commit secrets, tokens, PATs, private subscriptions, SSH keys, node credentials, API keys, or private machine config.
