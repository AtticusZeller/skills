# AtticusZeller Skills

个人 Agent 技能与开发机初始化工具，适用于 Codex、Claude Code、Pi 和 Antigravity。

## Skill Scopes

以[技能清单](manifests/skills.json)中的 `scope` 为准。

| 作用域 | 安装位置 | 适用场景 |
|---|---|---|
| `global` | `~/.agents/skills`（Codex、Pi）、`~/.claude/skills`、`~/.gemini/config/skills`（Antigravity） | 所有会话 |
| `skillset` | `~/skillsets/<group>` 下的 `.agents/skills` 和 `.claude/skills`；可用 `SKILLSETS_DIR` 改根目录 | 无代码仓库的任务，在对应分组目录启动 Agent |
| `bundle` | 按需安装到目标仓库的 `.agents/skills` 和 `.claude/skills` | 为特定仓库安装一组技能 |

Orca 和 Context7 的 `find-docs` 由各自的工具管理；安装脚本和 `doctor.sh` 会跳过它们。仅限手动调用的技能用 `/name` 或 `$name` 启动。Pi 加载项目级技能前需要信任对应目录，例如在该目录运行 `pi -a`。

## 安装与更新

克隆仓库并安装 `global` 和 `skillset` 技能。先用 `--dry-run` 查看将要安装或移除的内容。

```bash
git clone https://github.com/AtticusZeller/skills.git ~/dev/skills
cd ~/dev/skills
bash scripts/install-skills.sh --dry-run
bash scripts/install-skills.sh
```

更新时在同一目录执行 `git pull`，再运行 `bash scripts/install-skills.sh`。用 `npx skills update -g` 更新全局第三方技能。

用下面的命令查看技能包，并把 `ml` 安装到指定仓库。省略 `--target` 时，目标是当前目录。

```bash
bash scripts/install-bundle.sh --list
bash scripts/install-bundle.sh ml --target ~/dev/my-model
```

在目标仓库提交 `.agents/skills`、`.claude/skills` 和 `skills-lock.json`。其他机器运行 `npx skills install` 恢复，维护者运行 `npx skills update -p` 更新。

## 初始化开发机

没有本仓库副本时，先把初始化技能安装到 `machine` 技能组：

```bash
mkdir -p ~/skillsets/machine && cd ~/skillsets/machine
npx skills add AtticusZeller/skills --skill bootstrap-dev-machine -a codex -a claude-code -a pi -a antigravity -y --full-depth
```

- 先读[开发机初始化指南](skills/bootstrap-dev-machine/SKILL.md)，再运行 [Linux 初始化脚本](skills/bootstrap-dev-machine/scripts/bootstrap-dev-machine.sh)或 [macOS 初始化脚本](skills/bootstrap-dev-machine/scripts/bootstrap-dev-machine-macos.sh)。先传入 `--dry-run` 查看改动。macOS 仅在传入 `--set-default-terminal` 时更改 Ghostty 的文件关联。
- 初始化指南也链接到可单独查看的 [Herdr 预设](skills/bootstrap-dev-machine/assets/herdr-config.toml)。
- 装好 Pi 后，可以运行 [Pi 配置安装脚本](skills/bootstrap-dev-machine/scripts/install-pi-config.sh)。它需要 Bash 和 `jq`，只补充缺失项，保留现有配置。重新启动 Pi 或执行 `/reload` 后生效。账号登录需单独完成。
- 在已配置的 Linux 或 macOS 上，运行 [doctor.sh](skills/bootstrap-dev-machine/scripts/doctor.sh) 检查差异。默认只读；`--sync` 和 `--ignore` 会改动本机状态。

## 技能索引

每个个人技能的入口和用法见下表。第三方技能按来源安装，完整名单与作用域见[技能清单](manifests/skills.json)。

| 技能 | 用途 |
|---|---|
| [remote-machines](skills/remote-machines/SKILL.md) | 通过私有机器清单连接远程主机、执行命令和管理任务 |
| [plan-issue](skills/plan-issue/SKILL.md) | 调研需求，建立 GitHub Issue 合同并等待确认 |
| [ship-issue](skills/ship-issue/SKILL.md) | 在独立工作树实现已确认的 Issue，并交付拉取请求 |
| [verify-pr](skills/verify-pr/SKILL.md) | 独立验证拉取请求并记录结论 |
| [eval](skills/eval/SKILL.md) | 在隔离沙盒中用真实 Agent 验证技能行为 |
| [show-me-your-work](skills/show-me-your-work/SKILL.md) | 记录关键决策和证据，供交接时审查 |
| [repo-docs](skills/repo-docs/SKILL.md) | 区分根目录文档职责，检查 README 行数和 `docs/` 允许清单 |
| [codebase-map](skills/codebase-map/SKILL.md) | 根据指定提交在仓库外生成代码地图 |
| [correct](skills/correct/SKILL.md) | 把反复出现的错误转为可验证的防护规则 |
| [reflect](skills/reflect/SKILL.md) | 把会话中可复用的经验写入技能 |
| [create-verification-skill](skills/create-verification-skill/SKILL.md) | 为项目定义独立的验证流程 |
| [bootstrap-dev-machine](skills/bootstrap-dev-machine/SKILL.md) | 初始化 Linux 或 macOS 开发机 |
| [第三方技能](manifests/skills.json) | 包含 `technical-writing`、`unslop`、`clean-comments`、`modern-python`、`gh-cli` 等；`ml` 包含 `hf-cli` 和 `wandb-primary` |

配置 Context7 时，运行 [setup-context7.sh](scripts/setup-context7.sh)，避免 `ctx7 setup` 重复写入 `find-docs` 已覆盖的规则。需要登录时，请完成其认证流程。

## OfficeCLI

[OfficeCLI](https://github.com/iOfficeAI/OfficeCLI) 自带二进制文件和 `officecli` 技能，独立于本仓库安装。按上游文档安装后，用 `officecli install` 注册到探测到的 Agent。只装技能时运行 `officecli skills install`；没有二进制文件时也可以直接阅读[技能说明](https://officecli.ai/SKILL.md)。

## 维护

提交前，在仓库根目录检查校验结果、技能发现与安装范围：

```bash
bash scripts/validate-skills.sh
npx skills add . --list --full-depth
bash scripts/install-skills.sh --dry-run
```

发布后，用 `npx skills add AtticusZeller/skills --list --full-depth` 检查远端是否能发现技能。

## 安全边界

不要提交令牌、私有订阅、SSH 密钥、软件包仓库凭据、API 密钥或本机私有配置。
