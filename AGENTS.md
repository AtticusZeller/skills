# Skills · Agent Guide

Public personal agent-skill repository (`AtticusZeller/skills`, default branch `main`). See [README.md](README.md) for human-facing setup and usage.

## Boundaries

- `external-managed` skills (Orca, Context7 `find-docs`) take no `scope`; set up Context7 via `scripts/setup-context7.sh` instead of `ctx7 setup` directly.
- Register external skill dependencies in `manifests/skills.json` rather than vendoring source, unless the user explicitly approves a maintained mirror; keep secrets and local-machine artifacts out of git.
- Give repeatable multi-step setups one idempotent executable entry point; store fixed or generated files in `assets/` and deploy them via deterministic scripts rather than Markdown fences.
- Use `scripts/` only for deterministic helpers meant to be run directly; add new validation or handoff scripts when a real mistake class repeats (via `/correct`) rather than writing speculative glue scripts.
- Keep atomic workflow skills (`design-rfc`, `plan-issue`, `ship-issue`, `verify-pr`) self-contained for solo use with positive framing; keep multi-agent routing, worker kickoff contracts, and external publishing ownership in the [Coordinator](skills/coordinate/SKILL.md), its [worker contract](skills/coordinate/references/worker.md) and playbooks.
- Put cross-skill global rules (language, reporting, engineering ownership) in `skills/bootstrap-dev-machine/assets/agents/common.md` rather than duplicating patches across skills; keep `L1–L5` layer labels scoped to `correct` and use concrete terms in daily workflow skills and templates.
- Keep skills to workflow contracts and judgment for strong models: state each rule once at its reader's layer (router vs worker vs playbook), defer format enforcement to scripts, and omit defensive common-sense caveats.
- Changes to reusable skill instructions follow the [documentation approval rule](skills/repo-docs/SKILL.md#approval).
- Submit every system or skill prompt edit by PR. Before merging, run `/eval` for these edits and new or substantially changed skills. Compare baseline and candidate on identical real tasks and edge cases in fresh sessions. Refine and shorten, then retest the final text. Show the intended behavior change or preserved behavior and gaps in the PR using tool traces and artifacts.

## Module Map

| Path | Owns / Interfaces |
|---|---|
| `skills/<name>/` | Personal skills (`SKILL.md`, `agents/openai.yaml`, optional `scripts/`, `assets/`, `references/`, `playbooks/`) |
| `manifests/skills.json` | Skill sources and install scopes (`global`, `skillset`, `bundle`) |
| `scripts/` | Validation (`validate-skills.sh`, `skills-manifest.mjs`), installers (`install-skills.sh`, `install-bundle.sh`), `setup-context7.sh` |
| `docs/` | Allowlisted repository docs (`docs/.docs-allowlist`, `docs/experiments.md`) |

## Gate Commands

| Check | Command |
|---|---|
| Scoped validation (skill-only edits) | `bash scripts/validate-skills.sh --changed` (or `--skill <name>`) |
| Scoped local sync (skill-only edits) | `bash scripts/install-skills.sh --changed` (or `--skill <name>`) |
| Full validation (`scripts/`, `manifests/`, new/moved skills) | `bash scripts/validate-skills.sh` |
| Local discovery & dry-run | `npx skills add . --list --full-depth && bash scripts/install-skills.sh --dry-run` |
| Post-push discovery | `npx skills add AtticusZeller/skills --list --full-depth` |

## Workflow Hooks

- **Existing skills**: use scoped checks and sync. `--changed` selects working-tree edits. Add `--base <ref>` for committed changes or use `--skill <name>` to exclude unrelated edits.
- **Adding or moving a skill**: create `skills/<name>/{SKILL.md,agents/openai.yaml}`, add its scope to `manifests/skills.json` (manual-only unless it should trigger implicitly), run `/eval`, run full validation (`bash scripts/validate-skills.sh`), and install locally with `bash scripts/install-skills.sh`.
- **Publishing**: all changes to `main` require a PR, including issue-free work. Review the diff before pushing the topic branch. After an authorized squash merge, run post-push discovery.

## Enforcement

| Rule | Enforced by |
|---|---|
| `README.md` (`<= 150`), `AGENTS.md` (`<= 100`), `common.md` (`<= 100`) length, and `docs/.docs-allowlist` | `bash scripts/validate-skills.sh` (`check-docs.sh`) |
| Manifest scopes, personal-only `skills/`, `SKILL.md` `< 80` lines (ratchet), manual-only dual switches, dangling `/skill` refs, `metadata.sources*`/`requires*` declarations, no per-skill `README*` | `node scripts/skills-manifest.mjs check` |
| Skill frontmatter, asset executable helpers, and per-skill regression tests | `bash scripts/validate-skills.sh` |
| `README.md` human-facing vs `AGENTS.md` agent-facing, eval & PR verification quality | Code review |
