# <Topic> Spec

## 1. Method Overview

- **Inputs / outputs:** <what the method consumes and produces>
- **Core mechanism:** <how learning or inference improves the output; add a compact diagram if helpful>

## 2. Model Definitions and Implementation Choices

### Shared Symbols and Conventions

| Symbol | Shape / Type | Meaning | Source |
|---|---|---|---|
| `<sym>` | `<shape>` | `<definition>` | `<paper / reference / local>` |

### <Component Name>

- **Purpose and I/O:** <role, inputs, outputs>
- **Mathematical definition and objective:** <LaTeX formula for representation, loss, or target>
- **Data representation and transforms:** <transforms; reference shared transforms instead of repeating>
- **Implementation structure and rationale:** <flattening/reshaping, architecture details, rationale>
- **Selected structural parameters:** <parameters, distinguishing code default vs selected config>

> <Optional local observation or hypothesis with attribution label per judgment-attribution.md>

## 3. Data Construction and Training Workflow

- **Preparation (masks, labels, targets):** <how collection or preprocessing produces training inputs>
- **Stage transitions and scheduling:** <start, switch, finish, and resume rules; artifact flow>
- **Training recipe:** <optimizer, batch size, data budget, and schedules beside the stage they govern>

## 4. Experimental Details and Discussion

### <Consequential Choice>

- **Question / hypothesis:** <what was tested>
- **Alternatives tried:** <variants compared>
- **Observations:** <summary with links to [experiments.md](experiments.md)>
- **Decision:** `adopted` | `retained` | `set-aside` | `inconclusive` | `untested` — <attribution label and date if human decision>
- **Remaining uncertainty:** <what remains open>
