# Judgment Attribution

Write direct measurements plainly without a label. Label every non-measured judgment with its
source (and date for decisions); keep these five labels verbatim regardless of document language:

| Label | Use for |
|---|---|
| `用户判断` | Human judgment or inference from discussion |
| `用户结论` | Human conclusion drawn from evidence |
| `用户决定（YYYY-MM-DD）` | Human decision, with the date it was made |
| `Agent 推断` | Agent inference; state what it rests on |
| `未验证` | Added to any label above when nothing has tested it yet |

## Rules

- Never merge a human judgment and an agent inference into one unattributed claim.
- Never upgrade an `Agent 推断` into a plain finding until a cited measurement confirms it.
- Never present an upstream or paper claim as local verification; name its source.
- Preserve the human's judgments from discussion—even when unverified, conflicting with data, or
  disagreed with—under their label, placing conflicting evidence or disagreement beside them.

```markdown
成功率从前 50 回合的 21/50 升到后 100 回合的 86/100（Fisher p<0.001）。
用户判断：提升主要来自示教起点更靠近插入口。
Agent 推断（未验证）：critic 在第 120 回合后才开始区分成功与失败，依据是 Q 均值在该点后分化；需按回合拆分 Q 分布确认。
用户决定（2026-10-19）：之后的单任务实验统一用随机种子 + 150 步。
```
