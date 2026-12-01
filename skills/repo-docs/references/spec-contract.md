# `<topic>-spec.md` Contract

A spec is the source of truth for one method topic (e.g., `rlt-spec.md`). Researchers read it
before the code; the implementation must satisfy it.

## Keep

- Definitions, workflow rules, state diagrams, and data structures.
- Algorithm formulas (LaTeX) for representations, losses, targets, and budgets.
- Worked numeric examples where they clarify a formula's consequence.
- One sentence of rationale or cost when a rule is not self-evident.
- Implementation choices, structural parameters, the selected training recipe, and the
  experiment-informed discussion that explains them.

Explicitly distinguish source and scope for every statement:

- paper or upstream requirement, reference-implementation behavior, local implementation choice,
  and experimental evidence;
- code default, selected configuration, and single-run override.

## Boundaries

Non-spec content follows `SKILL.md`. Within a spec:

- Link supporting run records in `experiments.md` instead of copying full run records.
- Leave line-level implementation mapping to the code.
- Keep current adopted definitions and workflow unambiguous; never present an alternative as the
  baseline instruction. Put alternatives in the discussion section and tag each option `adopted`,
  `retained`, `set-aside`, `inconclusive`, or `untested`.

## Paper-Reproduction Specs

1. **Method overview.** Short intuitive explanation of inputs used, outputs produced, and how
   learning improves it, plus a compact architecture or flow diagram when helpful; defer formulas
   and configuration to later sections.
2. **Model definitions and implementation choices.** Define shared symbols, dimensions, indexing
   conventions, and operators first. Then per component: purpose and inputs/outputs, mathematical
   definition and objective, data representation and transforms, implementation structure and
   rationale, selected structural parameters. State shared transforms once and reference them. Keep
   math at the level of modeled objects; put implementation-only flattening, reshaping, and
   concatenation in the implementation explanation.
3. **Data construction and training workflow.** How data and model artifacts move through
   preparation, training stages, sample construction, and update scheduling, including when stages
   start, switch, finish, or resume. Explain how collection or preparation produces masks, labels,
   and targets before explaining how training uses them. Place optimizer settings, batch sizes,
   data budgets, and schedules beside the workflow they control.
4. **Experimental details and discussion.** Per consequential choice: question or hypothesis,
   alternatives tried, observations, current decision (tagged per Boundaries), remaining
   uncertainty, and links to `experiments.md`.

Place a brief local observation or hypothesis beside the loss or component it concerns as a
blockquote (`>`) with its status and attribution per
[judgment-attribution.md](judgment-attribution.md); keep cross-component discussion and final
decisions in section 4.

## Consistency Checks

- Check formulas against implementation conventions (tensor shapes, reductions, units, masks,
  transforms, update timing); current code alone does not prove intended behavior.
- When reorganizing, keep in-scope rules and examples and honor approved deletions; never restore
  removed sections or recast an implementation bug as a design alternative.
- Surface contradictions and unresolved choices instead of resolving them silently.
- Present the outline before a substantial reorganization; when approval is required before
  writing, show the concrete content and wait.
- Before delivery, verify notation, links, configuration provenance, and internal consistency.
