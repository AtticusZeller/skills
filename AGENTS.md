# Repository Agent Guide

This repository publishes AtticusZeller's personal agent skills. Keep it installable with:

```bash
npx skills add AtticusZeller/skills --list --full-depth
```

## Repository Rules

- Personal skills live under `skills/<skill-name>/`. Agents on any machine are pointed here (`~/dev/skills`) when a reusable workflow is worth keeping as a skill.
- Every skill must contain a valid `SKILL.md` with `name` and `description` frontmatter.
- Skill names use lowercase letters, digits, and hyphens only.
- Keep root `README.md` human-facing and this `AGENTS.md` agent-facing.
- Do not copy third-party skill source into this repository.
- Every personal and third-party skill is listed in `manifests/skills.json` with a scope: `global`, `skillset` or `bundle`. `scripts/install-skills.sh` installs global and skillset skills; `scripts/install-bundle.sh` installs bundles into a target repository.
- Skills another tool installs and updates (Orca, Context7 `find-docs`) are `source: external-managed`, with no scope: install scripts and doctor skip them. Do not give them a scope; two installers would overwrite each other. Set up Context7 with `scripts/setup-context7.sh`, not `ctx7 setup` directly, which also writes rules that duplicate `find-docs`.
- Personal skills that should not trigger on their own are manual-only: `disable-model-invocation: true` in `SKILL.md` and `policy.allow_implicit_invocation: false` in `agents/openai.yaml`; validation fails if only one is set. Third-party skills keep their upstream frontmatter.
- Do not commit tokens, PATs, private subscriptions, SSH keys, node credentials, API keys, or machine-private config.
- Do not add README files inside individual skill folders; put human-facing repo docs in the root `README.md`.
- Validate before commit and push:

```bash
bash scripts/validate-skills.sh
npx skills add . --list --full-depth
bash scripts/install-skills.sh --dry-run
```

## Publishing

- GitHub target: `AtticusZeller/skills`.
- Visibility: public.
- Use `main` as the default branch.
- Before publishing, confirm `git status --short` only shows intended repo files.
- After pushing, verify remote install discovery:

```bash
npx skills add AtticusZeller/skills --list --full-depth
```

## Adding a Skill

1. Create `skills/<skill-name>/SKILL.md` and `agents/openai.yaml`, following the existing skills.
2. Add it to `manifests/skills.json` with a scope: `global` if it helps in any session, `skillset` if it is used by starting an agent in `~/skillsets/<group>` without a code repository, `bundle` if it belongs to specific repositories.
3. Decide auto or manual-only; make it manual-only unless it should trigger on its own.
4. Run a real single-run sandbox eval via `/eval` for any new or substantially changed skill before merging.
5. Validate, then run `bash scripts/install-skills.sh` to install it on this machine.

A third-party skill gets a manifest entry with its GitHub repository as `source`.

## Skill Maintenance

- Keep personal `SKILL.md` strictly under 80 lines (target `<= 50` lines; `> 50` warns, `>= 80` fails; pre-existing skills are ratcheted at their current ceiling and cannot grow); move detailed workflows into `references/`.
- Require a real single-run sandbox eval via `eval` before merging any new or substantially changed skill; PR Verification must state what behaviors and invariants each check verified rather than bare command names and `exit 0`.
- Use `scripts/` only for deterministic helpers that are useful to run directly.
- Give repeatable multi-step setup workflows one idempotent executable entry point; keep Markdown focused on inputs, boundaries, and recovery.
- Fixed or long generated files must live in `assets/` or explicit templates and be deployed by a deterministic script. Never instruct an agent to reconstruct, summarize, or copy executable output from a Markdown fence.
- Any skill with fixed templates or deployable assets must include an executable helper and a regression check that proves template fidelity and idempotency.
- Keep generated or local-machine artifacts out of the repo, except deterministic
  upstream mirror outputs maintained by a checked-in sync script.
- If adding an external skill dependency, update `manifests/skills.json`
  instead of vendoring it unless the user explicitly approves a maintained mirror.
