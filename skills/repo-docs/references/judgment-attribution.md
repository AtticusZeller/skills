# Judgment Attribution

Write direct measurements (numbers, observed curves) plainly without a label. Label every
non-measured judgment with its source—and its date when it is a decision—so later readers can tell
measured facts, human decisions, and agent guesses apart:

| Label | Use for |
|---|---|
| `用户判断` | The human's judgment or inference from discussion |
| `用户结论` | A conclusion the human drew from the evidence |
| `用户决定（YYYY-MM-DD）` | A decision the human made, with the date it was made |
| `Agent 推断` | An inference the agent drew; state what it rests on |
| `未验证` | Added to any of the above when nothing has tested it yet |

Keep these labels verbatim so they stay searchable regardless of document language.

Rules:

- Never merge a human judgment and an agent inference into one unattributed claim.
- Never upgrade an inference into a finding; an `Agent 推断` becomes a plain statement only after
  a measurement confirms it and the record cites that measurement.
- Do not present an upstream or paper claim as local verification; name its source.
- Keep the human's judgments from discussion—including unverified claims, claims conflicting with
  data, and claims you disagree with—under their label, with conflicting evidence or your
  disagreement and reason beside them.

Example:

```markdown
成功率从前 50 回合的 21/50 升到后 100 回合的 86/100（Fisher p<0.001）。
用户判断：提升主要来自示教起点更靠近插入口。
Agent 推断（未验证）：critic 在第 120 回合后才开始区分成功与失败，依据是 Q 均值在该点后分化；
需要按回合拆分 Q 分布确认。
用户决定（2026-10-19）：之后的单任务实验统一用随机种子 + 150 步。
```
