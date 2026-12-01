# `experiments.md` Contract

`experiments.md` records runs newest-first (one section per run or tightly related batch) and
holds experimental evidence rather than method definitions.

## File Header and Section Title

Start with a short header naming the three-part section structure below and linking the method
spec that defines the fields; insert each new section directly after the header. An optional top
summary table (one row per run, shared columns, each row linking its section) is allowed when runs
are compared repeatedly.

```markdown
## YYYY-MM-DD · <config>/<run name> — <one-sentence purpose>
```

## 1 Raw Record

Observations only, no interpretation. A reader a year later must be able to reconstruct from this
part alone what ran and what came out, without being steered by conclusions.

- **Run identity:** experiment-tracker URL (e.g., W&B) with project, run id, and group.
- **Code version:** commit hash, commit title, and branch of every repository that ran.
- **Task, data, and weights:** task name, checkpoint paths and steps, normalization or dataset
  fingerprints, precision, seed.
- **End state:** finished, crashed, or killed; wall time; stopping unit; subset used by the
  statistics below; failure or stop reason when abnormal (ask the operator).
- **Configuration affecting the result:** table by group / parameter / value, bolding values
  changed since the previous run. Name omitted structural parameters and link their authoritative
  source so "not recorded" and "not present" stay distinct.
- **Primary metrics:** split by every confounding factor (see Splitting Primary Metrics).
- **Training and execution observations:** first and last values and monotonicity of time-series
  metrics (full curves stay in the tracker). Record engineering health (non-finite values,
  fallbacks, drops, timing margins) even when clean, as the next baseline.
- **Operator observations:** what the human saw, why they intervened, and mid-run changes,
  attributed to them.

## 2 Analysis

One conclusion per subsection; headings state the conclusion, not the metric name (`#### Q is flat
because the critic rates the actor poorly`, not `#### Q analysis`).

Every conclusion traces to numbers in part 1. Separate three claim types:

- **Observation:** direct reading or computation (rate, correlation, p-value).
- **Inference:** observation plus code semantics, citing the code location so a reader can recheck.
- **Conjecture:** explanation not yet separated by evidence. Mark `**未验证**：…` and record the
  settling measurement in part 3.

Attribute all non-measured claims per [judgment-attribution.md](judgment-attribution.md).

## 3 Evidence Gaps and Follow-Up

List what this run cannot establish as facts about evidence gaps, each naming the measurement that
would answer it (e.g., "no autonomous evaluation denominator was logged, so the 70–80% estimate
cannot be recomputed"), not as tasks.

Put follow-up actions (candidate changes, acceptance criteria, risks, next-run plans) and deferred
items in GitHub issues per `SKILL.md`, and end the section with a link to each issue:

```markdown
后续方案与暂不处理项：<owner>/<repo>#<n>
```

When a later run settles a gap, add a new section; do not rewrite the old record's evidence.

## Splitting Primary Metrics

Before recording a success rate or return, check what else in the logs could produce it: human
intervention, automatic retry, early truncation, curriculum or difficulty changes, or
evaluation/training overlap.

Split along every such factor, list every group, and state in part 2 which group is the comparison
that matters. Include `n` and a significance test per group (`14/29 = 48.3%, Fisher p=1.0`, never
a bare `48.3%`), plus the comparable baseline segment (e.g., the pre-intervention part of the same
run) and its size.

## Boundaries

- One run, one task, one seed is directional evidence; do not write a suite-level or
  algorithm-level claim from it.
- Record an in-flight run with its state and data cut-off time.
