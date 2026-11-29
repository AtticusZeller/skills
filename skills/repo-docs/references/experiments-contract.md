# `experiments.md` Contract

`experiments.md` records runs, newest first, one section per run or tightly related batch of runs.
It answers: who ran what, under which configuration, what came out, and whose conclusion each
judgment is. The method's spec explains the method; this file holds the evidence.

## File Header

Create the file with a short header: the three-part section structure below, and a link to the spec
that defines the fields the records use. Insert each new section after the header, before the
previous newest section.

An optional summary table at the top (one row per run, shared columns) is allowed when runs are
compared repeatedly; each row links to its section.

## Section Title

```markdown
## YYYY-MM-DD · <config>/<run name> — <one-sentence purpose>
```

## 1 Raw Record

Observations only, no interpretation. A reader a year later must be able to rebuild from this part
alone what ran and what came out, without being steered by the conclusions.

Include:

- **Run identity:** experiment-tracker URL (for example W&B) with project, run id, and group.
- **Code version:** commit hash, commit title, and branch of every repository that ran.
- **Task, data, and weights:** task name, checkpoint paths and steps, normalization or dataset
  fingerprints, precision, seed.
- **End state:** finished, crashed, or killed; wall time; the unit where it stopped; and the subset
  the statistics below use. When the run did not finish normally, record the reason (ask the
  operator).
- **Configuration that affects the result:** a table by group / parameter / value, with values
  changed since the previous run in bold. Name the structural parameters left out and point at
  their authoritative source, so "not recorded" and "not present" stay distinct.
- **Primary metrics:** split by every factor that could carry the number on its own (see below).
- **Training and execution observations:** first and last values of time-series metrics and whether
  they are monotonic; the full curve stays in the tracker. Record engineering health (non-finite
  values, fallbacks, drops, timing margins) even when clean, since a clean run is the next baseline.
- **Operator observations:** what the human saw, why they intervened, and what changed mid-run,
  attributed to them.

## 2 Analysis

One conclusion per subsection, and the heading states the conclusion, not the metric name
(`#### Q is flat because the critic rates the actor poorly`, not `#### Q analysis`).

Every conclusion traces to numbers in part 1. Keep three kinds of claim apart:

- **Observation:** a direct reading or a direct computation (rate, correlation, p-value).
- **Inference:** observation plus code semantics. Give the code location so a reader can recheck it.
- **Conjecture:** an explanation no evidence has separated yet. Mark it `- [ ] **未验证**：…` and
  state how to verify it.

Keep the human's judgments from the discussion, attributed, including the unverified ones and the
ones you disagree with; say where you disagree and why. Labels follow
[judgment-attribution.md](judgment-attribution.md).

## 3 Next Steps

Unconfirmed candidate changes, ordered by how well they explain the part 2 findings, not by cost.
Each candidate states what to change, the supporting evidence, the observable criterion that will
confirm or refute it after the next run, and known risks. A candidate without a criterion cannot be
judged next round.

`- [ ]` marks a candidate not yet confirmed or run. A candidate the human confirms becomes a GitHub
issue; do not turn candidates into tasks before that.

End with `#### 暂不处理`: phenomena deliberately left alone this round, one sentence each on why.
Without it, the next round rediscovers and re-discusses them.

## Splitting Primary Metrics

A single success rate or return is usually contaminated by something else. Before recording it, ask
what else in the logs could produce it: human intervention, automatic retry, early truncation,
curriculum or difficulty changes, overlap between evaluation and training sets.

Split the metric along each such factor, list every group, and say in part 2 which group is the
comparison that matters. Give `n` and a significance test with each group: `14/29 = 48.3%,
Fisher p=1.0` is usable; a bare `48.3%` gets read as a conclusion. Name the comparable baseline
segment (for example the pre-intervention part of the same run) and its size.

## Boundaries

One run, one task, one seed is directional evidence. Do not write a suite-level or algorithm-level
claim from it. Record a run still in flight with its state and the cut-off time of the data used.
When the data cannot answer a question, record which measurement would.
