# 用 check-docs.sh 检查仓库文档

从仓库根目录运行。下列命令适用于已将 `check-docs.sh` 复制到仓库 `scripts/` 的项目：

```bash
bash scripts/check-docs.sh docs
bash scripts/check-docs.sh docs --readme
bash scripts/check-docs.sh --readme-only
bash scripts/check-docs.sh --staged docs --readme
bash scripts/check-docs.sh --staged --readme-only README.md
```

`check-docs.sh docs` 和 `check-docs.sh --staged docs` 仍然只检查允许清单。`--readme` 启用两项检查，`--readme-only` 跳过允许清单检查。两个选项都可以紧接文件路径，默认读取当前目录的 `README.md`。在组合模式下省略 README 路径时，把 `DOCS_DIR` 放在 `--readme` 前面。

普通模式读取工作区。`--staged` 读取 Git 索引中的完整提交快照，忽略未暂存的修改；指定的 README 必须存在于索引中。路径相对于调用目录，也可使用仓库内的绝对路径。

`--readme-warn N` 和 `--readme-max N` 覆盖默认的 100 和 150 行。阈值是非负整数，告警阈值不得超过上限。空行和末尾没有换行符的行也计入总数。

| README 行数 | 输出 | 退出码 |
|---|---|---|
| 不超过告警阈值 | 无 | 0 |
| 超过告警阈值，未超过上限 | `[WARN]` 写入标准输出 | 0 |
| 超过上限 | `[FAIL]` 写入标准错误 | 1 |

组合模式下，任一检查失败即返回 1。参数错误或无法读取检查输入时返回 2。运行 `scripts/check-docs.sh --help` 查看允许清单的通配符语法。

## 接入提交钩子和持续集成

- 将 `scripts/check-docs.sh` 复制到目标仓库，避免钩子和持续集成依赖本机技能安装。用 `scripts/init-docs-check.sh --install-allowlist docs` 生成允许清单，再按 `SKILL.md` 的文档规则调整。
- 用 `scripts/init-docs-check.sh --print pre-commit` 或 `--print github-actions` 获取配置模板。在模板的检查命令末尾加上 `--readme` 以启用 README 检查。没有 `docs/` 的仓库可用 `--readme-only` 替换 `docs`。
- 对原生 Git 钩子，用 `git rev-parse --git-path hooks/pre-commit` 找到实际文件。先检查现有钩子，在最后的 `exec` 或 `exit` 之前加入 `--staged` 检查，保留现有内容。也可以通过 pre-commit、Husky 或 Lefthook 接入。

## 迁移已有的文档目录

先运行 `scripts/check-docs.sh --allowlist <target-allowlist> docs`，用外部清单审查现状，不改动目标仓库。将需要保留的知识移入清单允许的文档，按 `SKILL.md` 的规则转移讨论和计划，再提交清单并启用钩子。
