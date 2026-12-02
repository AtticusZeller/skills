# `<topic>-spec.md` Contract

Source of truth for one method topic (e.g., `rlt-spec.md`); implementation must satisfy it.
Scaffold structure with `scripts/init-docs-check.sh --print spec`.

## Hard Redlines

- **Provenance and scope:** For every claim or value, distinguish paper/upstream requirement,
  reference-implementation behavior, local choice, and experimental evidence; separately distinguish
  code default, selected configuration, and single-run override.
- **Unambiguous baseline:** Never present an alternative as the baseline instruction. Put
  alternatives in section 4 and tag each option `adopted`, `retained`, `set-aside`, `inconclusive`,
  or `untested`.
- **Attribution and placement:** Put brief local observations or hypotheses beside the loss or
  component as a blockquote (`>`) with status and attribution per
  [judgment-attribution.md](judgment-attribution.md); keep cross-component discussion and final
  decisions in section 4.
- **No copied run records or line maps:** Link runs in `experiments.md` instead of copying full
  records; leave line-level implementation mapping to the code.
- **Math vs implementation:** Write LaTeX formulas at the level of modeled objects; put flattening,
  reshaping, and concatenation in implementation prose. Define shared symbols, dimensions, indexing,
  operators, and shared transforms once and reference them.
- **Workflow ordering:** Explain how preparation produces masks, labels, and targets before how
  training consumes them; place optimizer, batch size, data budget, and schedules beside the stage
  they control.
- **Verify conventions and surface conflicts:** Check formulas against tensor shapes, reductions,
  units, masks, transforms, and update timing—current code alone does not prove intended behavior.
  Surface contradictions and unresolved choices explicitly rather than resolving them silently.
  Omit template sections that do not apply to the repository's domain.
