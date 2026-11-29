# `<topic>-spec.md` Contract

A spec is the source of truth for one method topic, such as `rlt-spec.md`. Researchers read it before
the code to understand the method; the implementation must satisfy it. When the method changes,
update the spec in the same change.

## Keep

- Definitions, workflow rules, state diagrams, and data structures.
- Algorithm formulas (LaTeX) for representations, losses, targets, and budgets.
- Worked numeric examples where they make a formula's consequence clear.
- One sentence of rationale or cost where a rule is not self-evident.
- Implementation choices, structural parameters, the selected training recipe, and the
  experiment-informed discussion that explains those choices.

Identify sources and scope. Keep these apart, and say which one each statement is:

- paper or upstream requirement, reference-implementation behavior, local implementation choice,
  and experimental evidence;
- code default, the selected configuration, and an individual run's override.

## Exclude

- Directory trees, module or function inventories, terminal output, and git history: the code and
  git already hold them.
- Complete run records: they belong in `experiments.md`; link the record that supports a choice.
- Maintenance history and bug stories: they belong in pull requests and commit messages.
- Reusable commands: they belong in scripts or task-runner targets.
- Plans and open proposals: they belong in GitHub issues.

Keep the current adopted definitions and workflow unambiguous. Discuss adopted, set-aside,
inconclusive, and untested options in the discussion section; never present an alternative as the
baseline instruction. Leave line-level implementation mapping to the code.

## Paper-Reproduction Specs

A spec that reproduces a paper follows this structure.

1. **Method overview.** A short intuitive explanation: what information the method uses, what it
   produces, and how learning improves it. Add a compact architecture or flow diagram when it helps.
   Leave formulas and configuration to later sections.
2. **Model definitions and implementation choices.** Define shared symbols, dimensions, indexing
   conventions, and operators first. Then, per component: purpose and inputs/outputs, mathematical
   definition and objective, data representation and transforms, implementation structure and
   rationale, selected structural parameters. State shared transforms once and reference them.
   Keep mathematical definitions at the level of the modeled objects; describe implementation-only
   flattening, reshaping, and concatenation in the implementation explanation.
3. **Data construction and training workflow.** How data and model artifacts move through
   preparation, training stages, sample construction, and update scheduling, and when stages start,
   switch, finish, or resume. Explain how collection or preparation produces masks, labels, and
   targets before explaining how training uses them. Put optimizer settings, batch sizes, data
   budgets, and schedules beside the workflow they control.
4. **Experimental details and discussion.** For each consequential choice: question or hypothesis,
   alternatives tried, observations, current decision, remaining uncertainty. Link full run records
   in `experiments.md` instead of copying them. Mark each option adopted, retained, inconclusive, or
   untested.

Place a brief local observation or hypothesis beside the loss or component it concerns as a
blockquote (`>`) with its status and attribution
([judgment-attribution.md](judgment-attribution.md)); keep cross-component discussion and final
decisions in section 4.

## Consistency Checks

- Check formulas against implementation conventions: tensor shapes, reductions, units, masks,
  transforms, and update timing. Current code alone does not prove intended behavior.
- When reorganizing a spec, keep the existing rules and examples that remain in scope and honor
  approved deletions; do not restore removed sections or recast an implementation bug as a design
  alternative.
- Surface contradictions and unresolved choices instead of resolving them silently.
- Present the outline before a substantial reorganization; when the user requires approval before
  writing, show the concrete content and wait.
- Before delivery, check notation, links, configuration provenance, and internal consistency.
