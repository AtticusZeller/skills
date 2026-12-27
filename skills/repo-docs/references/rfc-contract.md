# Architecture RFC Contract (`docs/rfcs/*-rfc.md`)

Default location is `docs/rfcs/*-rfc.md` (e.g., `docs/rfcs/0001-<topic>-rfc.md`, allowlist pattern `rfcs/*-rfc.md` relative to `docs/`).

- Each RFC explains one design, including the background, user needs, and reasons behind decisions that the code cannot convey. A concrete situation shows why the decision matters. When similar actions lead to different outcomes, a side-by-side example makes the distinction clear. Judgments follow the [source attribution rules](judgment-attribution.md). Unresolved points are marked as open.
- The form follows the design question.
  - **Modules.** An architecture diagram shows each module’s role and how modules interact.
  - **Interfaces.** Paired input and output examples show the data structure. A field table explains units and defaults where needed.
  - **Configuration.** An overview table shows where each group of settings belongs and what it controls. A configuration snippet illustrates how related fields work together.
- Each concept has one definition. Other mentions link directly to the defining section, even within the same RFC.
- Revisions update the original section and preserve unaffected agreements and existing link targets.
