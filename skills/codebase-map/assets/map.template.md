# {{TITLE}}

{{SNAPSHOT_LINE}}

## 1. Overview

```mermaid
flowchart LR
  subgraph runtime ["Host or Process"]
    entry["entry point"] -- "artifact" --> worker["worker"]
  end
```

<!-- One flowchart LR: subgraph per machine/process/deployable; artifacts on thin arrows, runtime links on thick bidirectional arrows, exceptions on dashed arrows explained above. Note omissions in one line below. -->

| Connection | How started | Driver | Request → Reply |
| --- | --- | --- | --- |
| — | — | — | — |

## 2. Entry Points

| Purpose | Runs on | Command | Inputs | Outputs |
| --- | --- | --- | --- | --- |
| — | — | — | — | — |

<!-- Define path placeholders once here and note notable gaps (for example, no offline eval entry). -->

## 3. File Map

```text
area/
  entry.py          brief role (at least two spaces after name)
  a.py · b.py       minor siblings grouped on one line
```

<!-- One text block per area; omit tests, caches, generated files, and empty __init__.py. -->

## 4. Module Interactions

<!-- One diagram per flow: flowchart for pipelines, sequenceDiagram (box/actor/loop/opt) for runtime loops, flowchart TB from real imports for layering. Put short shared conventions in unlabeled fences. -->

| Module | Inputs | Outputs |
| --- | --- | --- |
| — | — | — |

<!-- Keep this wire-protocol table where processes talk over a protocol; drop otherwise. -->

| Request | Sender provides | Reply |
| --- | --- | --- |
| — | — | — |

## 5. Branch Comparison

<!-- Keep only when comparing two branches; drop otherwise. -->

| Content | Branch A | Branch B |
| --- | --- | --- |
| — | — | — |

## 6. Known Couplings

<!-- Optional; drop if none. State facts only. -->

| Interface | Current assumption | Location |
| --- | --- | --- |
| — | — | — |
