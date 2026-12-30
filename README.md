# AtticusZeller Skills

Personal skills and developer machine setup tools for Codex, Claude Code, Pi, and Antigravity.

## Skill scopes

The [skill manifest](manifests/skills.json) lists each skill and its scope.

| Scope | Where skills install | When to use them |
|---|---|---|
| `global` | `~/.agents/skills` for Codex and Pi, `~/.claude/skills` for Claude Code, and `~/.gemini/config/skills` for Antigravity | In any session |
| `skillset` | `.agents/skills` and `.claude/skills` under `~/skillsets/<group>`. Set `SKILLSETS_DIR` to change the root. | Start your agent in the group directory for work outside a code repository. |
| `bundle` | `.agents/skills` and `.claude/skills` in a target repository | Install a set of skills for a specific project. |

Orca and Context7 manage their own skills; `doctor.sh` skips them. Full installation calls [setup-context7.sh](scripts/setup-context7.sh) to remove duplicate rules and link an installed `find-docs` for Antigravity (skip with `--skip-context7-setup`).

Call manual skills with `/skill:<name>` in Pi, `/<name>` in Claude Code, and `$<name>` in Codex. Project skills in Pi require trusting the directory (`pi -a` applies only to that run).

## Install and update

Clone the repository and install its global and skillset skills. Preview additions and removals with `--dry-run`.

```bash
git clone https://github.com/AtticusZeller/skills.git ~/dev/skills
cd ~/dev/skills
bash scripts/install-skills.sh --dry-run
bash scripts/install-skills.sh
```

To update everything, run `git pull` and `bash scripts/install-skills.sh`. To sync local edits under `skills/` without running a full install, run `bash scripts/install-skills.sh --changed [--base main]`. To sync specific `global` or `skillset` personal or third-party skills instead, run `bash scripts/install-skills.sh --skill <name>` (repeatable).

Update third-party global skills with repository invocation overrides—such as the manual-only `cloudflare` and `cf-cli` skills—with `bash scripts/install-skills.sh --skill <name>` (for example, `bash scripts/install-skills.sh --skill cloudflare --skill cf-cli`); running `npx skills update -g` directly can overwrite those overrides.

List the bundles or install `ml` in a project. Without `--target`, the installer uses the current directory.

```bash
bash scripts/install-bundle.sh --list
bash scripts/install-bundle.sh ml --target ~/dev/my-model
```

Commit `.agents/skills`, `.claude/skills`, and `skills-lock.json` in the target repository. Run `npx skills install` there to restore the skills on another machine, or `npx skills update -p` to update them.

## Set up a developer machine

If you do not have a checkout, install the machine setup skill first:

```bash
mkdir -p ~/skillsets/machine && cd ~/skillsets/machine
npx skills add AtticusZeller/skills --skill bootstrap-dev-machine -a codex -a claude-code -a pi -a antigravity -y --full-depth
```

- Read the [machine setup guide](skills/bootstrap-dev-machine/SKILL.md). Preview the [Linux setup script](skills/bootstrap-dev-machine/scripts/bootstrap-dev-machine.sh) or [macOS setup script](skills/bootstrap-dev-machine/scripts/bootstrap-dev-machine-macos.sh) with `--dry-run`. On macOS, pass `--set-default-terminal` only to change Ghostty's file associations.
- The guide also covers the [Herdr preset](skills/bootstrap-dev-machine/assets/herdr-config.toml).
- After installing Pi, use the optional [Pi profile installer](skills/bootstrap-dev-machine/scripts/install-pi-config.sh). It requires Bash and `jq` and preserves existing settings. Restart Pi or run `/reload`. Sign in separately.
- On a configured machine, run [doctor.sh](skills/bootstrap-dev-machine/scripts/doctor.sh) to check for differences. It is read-only unless you pass `--sync` or `--ignore`.

## Skill index

| Skill | Use it to |
|---|---|
| [remote-machines](skills/remote-machines/SKILL.md) | Connect to registered hosts and run jobs. |
| [coordinate](skills/coordinate/SKILL.md) | Coordinate [issue delivery](skills/coordinate/playbooks/issue-delivery.md), [issue-free](skills/coordinate/playbooks/issue-free.md), [design-first](skills/coordinate/playbooks/design-first.md), or [refactoring](skills/coordinate/playbooks/refactoring.md) workflows. See [experiments](docs/experiments.md). |
| [design-rfc](skills/design-rfc/SKILL.md) | Discuss an architecture RFC draft in chat and write the approved text to `docs/rfcs/` before planning. |
| [plan-issue](skills/plan-issue/SKILL.md) | Investigate a request and write scope, tasks, and acceptance criteria. |
| [ship-issue](skills/ship-issue/SKILL.md) | Implement authorized work with or without a GitHub Issue, verify it, and deliver a PR or local result. |
| [verify-pr](skills/verify-pr/SKILL.md) | Review a pull request independently and record the verdict. |
| [eval](skills/eval/SKILL.md) | Check how an agent uses a skill in an isolated workspace. |
| [show-me-change](skills/show-me-change/SKILL.md) | Summarize PR or branch changes by topic in Chinese, open the local review hub, and follow up on local annotations. Requires `bash scripts/install.sh` from [show-me-change](https://github.com/AtticusZeller/show-me-change). |
| [show-me-your-work](skills/show-me-your-work/SKILL.md) | Record decisions and evidence for a handoff. |
| [repo-docs](skills/repo-docs/SKILL.md) | Give the README and AGENTS guide distinct roles, require approval for high-impact docs, and check repository docs. |
| [codebase-map](skills/codebase-map/SKILL.md) | Map the source at a specific commit without adding files to the repository. |
| [correct](skills/correct/SKILL.md) | Turn recurring mistakes into enforceable checks. |
| [reflect](skills/reflect/SKILL.md) | Propose skill updates based on lessons from a session. |
| [create-verification-skill](skills/create-verification-skill/SKILL.md) | Define a project's independent verification workflow. |
| [bootstrap-dev-machine](skills/bootstrap-dev-machine/SKILL.md) | Set up a Linux or macOS developer machine. |
| [Third-party skills](manifests/skills.json) | Find sources and scopes for skills such as `technical-writing`, `unslop`, and `clean-comments`. The `ml` bundle includes `hf-cli` and `wandb-primary`. |

## OfficeCLI

Follow the [OfficeCLI installation guide](https://github.com/iOfficeAI/OfficeCLI). Run `officecli install` to register it with detected agents, or `officecli skills install` to install only the skill. You can read the [skill instructions](https://officecli.ai/SKILL.md) without the binary.

## Maintenance

See [AGENTS.md](AGENTS.md) for repository validation commands, PR requirements, and publishing checks.

## Safety

Do not commit tokens, private subscriptions, SSH keys, package registry credentials, API keys, or private machine configuration.
