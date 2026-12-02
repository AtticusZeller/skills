# `experiments.md` Contract

Holds experimental evidence (never method definitions), newest-first directly after the file header
(optional top summary table linking sections). Scaffold with
`scripts/init-docs-check.sh --print experiments`.

## Hard Redlines

- **Append-only evidence:** Never rewrite an earlier run's evidence when a later run settles a gap;
  add a new section. Record in-flight runs with their state and data cut-off time.
- **Part 1 (Raw Record) is observations only:** No interpretation. Bold config values changed since
  the previous run, and name omitted structural parameters with links to their source so "not
  recorded" and "not present" stay distinct. Log engineering health even when clean; ask the
  operator for abnormal stop reasons.
- **Split primary metrics by every confounder:** Check logs for human intervention, auto-retry,
  early truncation, curriculum/difficulty shifts, and eval/train overlap; split along every factor
  and list every group. Always report `k/n = %` plus a significance test (never a bare `%`) and the
  comparable baseline segment with its `n`; state in part 2 which comparison matters.
- **Part 2 (Analysis) headings and claim types:** One conclusion per subsection; headings state the
  conclusion, not the metric name. Trace every claim to part 1, separate Observation, Inference
  (cite `path:line`), and Conjecture (attributed with `未验证`, e.g. `Agent 推断（未验证）：…`, plus
  settling measurement in part 3) per [judgment-attribution.md](judgment-attribution.md).
- **Part 3 (Evidence Gaps) states gaps, not tasks:** List each gap as a fact plus its settling
  measurement. Put candidate changes, plans, and deferred items in GitHub issues per `SKILL.md` and
  end part 3 with `后续方案与暂不处理项：<owner>/<repo>#<n>` (omit when no issue applies).
- **Scope & non-applicable fields:** Omit template fields that do not apply to the domain (e.g.,
  training/RL fields for non-ML checks). One run, one task, one seed is directional evidence only;
  never make a suite-level or algorithm-level claim from it.
