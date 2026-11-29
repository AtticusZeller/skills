# `experiments.md` Contract

`experiments.md` records runs, newest first, one section per run or tightly related batch of runs.
It answers: who ran what, under which configuration, what came out, and whose conclusion each
judgment is. The method's spec explains the method; this file holds the evidence.

A record keeps only observations, attributed judgments, and evidence gaps. Proposals, candidate
changes, follow-up verification plans, and deliberately deferred topics are process content: they
go to a GitHub issue, and the record links that issue.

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
- **Conjecture:** an explanation no evidence has separated yet. Label it `**未验证**：…` and name
  the measurement that would settle it (an evidence gap, part 3).

Keep the human's judgments from the discussion, attributed, including the unverified ones and the
ones you disagree with; say where you disagree and why. Labels follow
[judgment-attribution.md](judgment-attribution.md).

## 3 Evidence Gaps and Follow-Up

List what this run cannot establish: each open question with the measurement that would answer it
(for example "no autonomous evaluation denominator was logged, so the 70–80% estimate cannot be
recomputed"). State gaps as facts about the evidence, not as tasks.

Candidate changes, their acceptance criteria and risks, the next run's plan, and topics left alone
this round go to a GitHub issue in the repository whose code the follow-up changes, following the
issue rule in `SKILL.md`: one issue per repository when the follow-up spans several, linked to each
other. The record may live in a different repository from that code, so name the target
explicitly (`gh issue create -R <owner>/<repo>`, or `gh issue comment <n> -R <owner>/<repo>` on an
open issue). End the section with a link to each issue:

```markdown
后续方案与暂不处理项：<owner>/<repo>#<n>
```

When the follow-up issue later settles a gap with a new run, that run gets its own section; do not
rewrite the old record's evidence.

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
