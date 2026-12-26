# AtticusZeller Skills

Personal skills and developer machine setup tools for Codex, Claude Code, Pi, and Antigravity.

## Skill scopes

The [skill manifest](manifests/skills.json) lists each skill and its scope.

| Scope | Where skills install | When to use them |
|---|---|---|
| `global` | `~/.agents/skills` for Codex and Pi, `~/.claude/skills` for Claude Code, and `~/.gemini/config/skills` for Antigravity | In any session |
| `skillset` | `.agents/skills` and `.claude/skills` under `~/skillsets/<group>`. Set `SKILLSETS_DIR` to change the root. | Start your agent in the group directory for work outside a code repository. |
| `bundle` | `.agents/skills` and `.claude/skills` in a target repository | Install a set of skills for a specific project. |

Orca 和 Context7 自行管理各自的技能。全量安装会调用 [Context7 设置脚本](scripts/setup-context7.sh)，清理重复规则并为已安装的 `find-docs` 建立 Antigravity 链接。可用 `--skip-context7-setup` 跳过。

在 Pi 中用 `/skill:coordinate` 显式调用技能。项目技能需要信任当前目录，`pi -a` 只对本次运行生效。Claude Code 使用 `/coordinate`，Codex 使用 `$coordinate`。

## Install and update

Clone the repository and install its global and skillset skills. Preview additions and removals with `--dry-run`.

```bash
git clone https://github.com/AtticusZeller/skills.git ~/dev/skills
cd ~/dev/skills
bash scripts/install-skills.sh --dry-run
bash scripts/install-skills.sh
```

To update everything, run `git pull` and `bash scripts/install-skills.sh`. For small edits to personal skills, sync only those skills without reinstalling third-party repos or Context7: `bash scripts/install-skills.sh --skill <name>` or `bash scripts/install-skills.sh --changed [--base main]`. Run `npx skills update -g` to update global third-party skills.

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
| [coordinate](skills/coordinate/SKILL.md) | 按[交付流程](skills/coordinate/playbooks/issue-delivery.md)推进需要 Issue 的任务，或用 [issue-free](skills/coordinate/playbooks/issue-free.md) 直接实施和验收。无论是否建 Issue，合入 `main` 都要通过 PR。见[实验记录](docs/experiments.md)。 |
| [design-rfc](skills/design-rfc/SKILL.md) | Align goals, module interfaces, and expected verification evidence in a design RFC before planning. |
| [plan-issue](skills/plan-issue/SKILL.md) | 调查需求，写清实施范围、任务和验收标准。 |
| [ship-issue](skills/ship-issue/SKILL.md) | 在专用工作树中实施已授权的任务，验证后准备 PR。 |
| [verify-pr](skills/verify-pr/SKILL.md) | Review a pull request independently and record the verdict. |
| [eval](skills/eval/SKILL.md) | Check how an agent uses a skill in an isolated workspace. |
| [show-me-change](skills/show-me-change/SKILL.md) | 先在独立的 `show-me-change` 应用仓库运行 `bash scripts/install.sh`，再用 `/skill:show-me-change` 按主题生成中文说明、打开跨仓库审阅中心或跟进本地批注。 |
| [show-me-your-work](skills/show-me-your-work/SKILL.md) | Record decisions and evidence for a handoff. |
| [repo-docs](skills/repo-docs/SKILL.md) | Give the README and AGENTS guide distinct roles and check repository docs. |
| [codebase-map](skills/codebase-map/SKILL.md) | Map the source at a specific commit without adding files to the repository. |
| [correct](skills/correct/SKILL.md) | Turn recurring mistakes into enforceable checks. |
| [reflect](skills/reflect/SKILL.md) | Propose skill updates based on lessons from a session. |
| [create-verification-skill](skills/create-verification-skill/SKILL.md) | Define a project's independent verification workflow. |
| [bootstrap-dev-machine](skills/bootstrap-dev-machine/SKILL.md) | Set up a Linux or macOS developer machine. |
| [Third-party skills](manifests/skills.json) | Find sources and scopes for skills such as `technical-writing`, `unslop`, and `clean-comments`. The `ml` bundle includes `hf-cli` and `wandb-primary`. |

## OfficeCLI

Follow the [OfficeCLI installation guide](https://github.com/iOfficeAI/OfficeCLI). Run `officecli install` to register it with detected agents, or `officecli skills install` to install only the skill. You can read the [skill instructions](https://officecli.ai/SKILL.md) without the binary.

## Maintenance

小改动用 `bash scripts/validate-skills.sh --skill <name>` 定向验证。`--changed` 只选工作区改动，已提交的改动需要加 `--base <ref>`。新增或移动技能、修改 `scripts/` 或 `manifests/` 时运行完整检查。

```bash
bash skills/repo-docs/scripts/check-docs.sh docs --readme --agents
bash scripts/validate-skills.sh
```

After publishing, verify that `npx skills add AtticusZeller/skills --list --full-depth` lists the skills.

## Safety

Do not commit tokens, private subscriptions, SSH keys, package registry credentials, API keys, or private machine configuration.
