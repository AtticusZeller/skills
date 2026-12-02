# Experiments

Each run section (newest-first) follows three parts: **1. Raw Record**, **2. Analysis**, and **3. Evidence Gaps and Follow-Up**. Method and field definitions live in [<topic>-spec.md](<topic>-spec.md).

## YYYY-MM-DD · <config>/<run name> — <one-sentence purpose>

### 1. Raw Record

- **Run identity:** <tracker URL, project, run id, group>
- **Code version:** <repo: commit hash, commit title, branch — for every repo that ran>
- **Task, data, and weights:** <task, checkpoint paths/steps, dataset/norm fingerprints, precision, seed>
- **End state:** <finished | crashed | killed | in-flight (cut-off time); wall time; stopping unit; stats subset; abnormal stop reason>

| Group | Parameter | Value |
|---|---|---|
| `<group>` | `<param>` | `**<changed value>**` / `<value>` |

- **Omitted structural parameters:** <named omissions linked to authoritative config/spec>
- **Primary metrics (split by confounders):**

| Segment / Confounder Group | Result (`k/n = %`) | Significance vs Baseline | Baseline Segment & `n` |
|---|---|---|---|
| `<group>` | `<k/n = x.x%>` | `<e.g., Fisher p=...>` | `<baseline, n=...>` |

- **Training and execution observations:** <first/last values and monotonicity; engineering health (NaNs, fallbacks, drops, timing margins) even when clean>
- **Operator observations:** <what the human saw, why they intervened, mid-run changes — attributed>

### 2. Analysis

#### <Conclusion stated as a claim, not a metric name>

- **Observation:** <direct reading or computation from part 1>
- **Inference:** <observation + code semantics citing `path:line`> (`Agent 推断`)
- **Conjecture:** `Agent 推断（未验证）`：<unseparated explanation; settling measurement recorded in part 3>

### 3. Evidence Gaps and Follow-Up

- <Evidence gap stated as a fact> — settling measurement: <measurement that resolves it>.

后续方案与暂不处理项：<owner>/<repo>#<n>
