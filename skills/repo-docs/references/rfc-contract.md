# Architecture RFC Contract (`docs/rfcs/*-rfc.md`)

Default location is `docs/rfcs/*-rfc.md` (e.g., `docs/rfcs/0001-<topic>-rfc.md`, allowlist pattern `rfcs/*-rfc.md` relative to `docs/`).

## Hard Redlines

- **Design-level ceiling:** Hold only goals and problem, module and interface boundaries, key trade-offs and non-goals, core models or formulas, and verification goals. Leave implementation details to code, tests, or `<topic>-spec.md`.
- **Target design only:** State agreed behavior and observable acceptance criteria. Code shows what happens today, not what should happen. Report implementation gaps separately in the PR, and leave open questions and migration tasks in issues. Link to a spec for detailed evidence.
- **Revise in place:** Preserve unaffected guarantees and inbound anchors. Replace superseded rules in their owning section.
- **Walk through one operation:** Explain why it starts, who decides, what happens next, and the result. Keep an existing main diagram focused on that flow. Move purely supporting modules into prose below it.
- **Write for two reading depths:** Explain the outcome without requiring a click. Link a rule at its point of use to its defining heading, even within this RFC. Give conditions, failure outcomes, and limits once. Link to other RFCs and specs instead of repeating their rules.
- **Attribution:** Use the [source labels](judgment-attribution.md). When the outcome is agreed but the actor, sequence, or default is not, describe only the outcome. Never promote plausible details to requirements. Mark unverified designs separately.
- **Prose hygiene:** Use `/technical-writing` and `/unslop` on major rewrites or when boilerplate and repetition accumulate.
