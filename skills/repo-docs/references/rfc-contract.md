# Architecture RFC Contract (`docs/rfcs/*-rfc.md`)

Default location is `docs/rfcs/*-rfc.md` (e.g., `docs/rfcs/0001-<topic>-rfc.md`, allowlist pattern `rfcs/*-rfc.md` relative to `docs/`).

## Hard Redlines

- **Design-level ceiling:** Hold only goals and problem, module and interface boundaries, key trade-offs and non-goals, core models or formulas, and verification goals. Leave implementation details to code, tests, or `<topic>-spec.md`.
- **Target design only:** Record only the settled target design. Keep current implementation gaps and migration tasks in `plan-issue` briefs or PRs, and move upstream source audits, derivations, and empirical benchmarks into a companion `docs/<topic>-spec.md` linked from the RFC.
- **Revise in place:** When syncing an RFC with code or design changes, rewrite the owning section in place and prune superseded rules instead of appending incremental patches. Use tables for structured contracts and direct prose.
- **Single source of truth and stable anchors:** Link to sibling RFCs or specs by section anchor rather than copying their rules. Preserve existing inbound anchors when revising headings.
- **Source attribution and status:** Label every non-measured claim by [judgment-attribution.md](judgment-attribution.md)—distinguish implemented facts (plain text with PR or code link), human requirements/decisions/judgments (`用户决定（YYYY-MM-DD）`, `用户判断`, `用户结论`), agent inferences (`Agent 推断`), and unverified conjectures or proposals (`未验证`). Never blend human requirements with agent inferences or unverified speculation.
- **Prose hygiene:** Use `/technical-writing` and `/unslop` on major rewrites or when boilerplate and repetition accumulate.
