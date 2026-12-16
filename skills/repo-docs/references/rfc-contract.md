# In-Repo Architecture RFC Contract

Applies when a repository explicitly allowlists committed RFCs in `docs/.docs-allowlist` (e.g., `rfcs/*-rfc.md`). Ephemeral proposals and pre-planning discussions stay in GitHub issues via `/design-rfc`.

## Hard Redlines

- **Design-level ceiling:** Hold only goals and problem, module and interface boundaries, key trade-offs and non-goals, core models or formulas, and verification goals. Leave implementation details to code, tests, or `<topic>-spec.md`.
- **Revise in place:** When syncing an RFC with code or design changes, rewrite the owning section in place and prune superseded rules instead of appending incremental patches. Use tables for structured contracts and direct prose.
- **Single source of truth and stable anchors:** Link to sibling RFCs or specs by section anchor rather than copying their rules. Preserve existing inbound anchors when revising headings.
- **Attribution and status:** Separate implemented facts (link to PRs or code), human decisions and judgments labeled per [judgment-attribution.md](judgment-attribution.md), and unverified proposals.
- **Prose hygiene:** Use `/technical-writing` and `/unslop` on major rewrites or when boilerplate and repetition accumulate.
