---
name: manage-personal-skills
description: Maintain and publish AtticusZeller's personal agent skills repository. Use when adding, updating, validating, publishing, pulling, or reinstalling personal skills from AtticusZeller/skills; when updating the skills manifest or installing skill bundles; or when preparing a fresh machine to consume these skills with npx skills add.
disable-model-invocation: true
---

# Manage Personal Skills

## Overview

Use this skill to keep the `AtticusZeller/skills` repository installable, safe, and easy to reuse from fresh machines. The repository contains original personal skills and `manifests/skills.json`, which gives every personal and third-party skill a scope: `global`, `skillset` (installed to `~/skillsets/<group>`) or `bundle` (installed per repository).

## Repository Shape

Expected layout:

```text
AGENTS.md
README.md
skills/<skill-name>/SKILL.md
manifests/skills.json
scripts/skills-manifest.mjs
scripts/install-skills.sh
scripts/install-bundle.sh
scripts/validate-skills.sh
```

## Workflow

1. Read root `AGENTS.md` before changing the repository.
2. For a new personal skill, create `skills/<skill-name>/SKILL.md` with valid `name` and `description` frontmatter, and add it to `manifests/skills.json` with a scope. A skill that should not trigger on its own is manual-only: set `disable-model-invocation: true` in `SKILL.md` and `policy.allow_implicit_invocation: false` in `agents/openai.yaml`; validation fails if only one is set.
3. Put detailed reusable guidance in `references/` and deterministic helpers in `scripts/` inside the skill directory. When a skill creates fixed or long files, store their exact bodies in `assets/` or explicit templates and make a script the only supported writer.
4. For third-party skills, add an entry to `manifests/skills.json` by default. Mirror source only when the user explicitly approves it and a deterministic sync script, provenance, drift check, and regression validation are present.
5. Run validation before committing:

```bash
bash scripts/validate-skills.sh
npx skills add . --list --full-depth
bash scripts/install-skills.sh --dry-run
```

6. Publish with `git` and `gh` only after confirming no secrets are staged.

## Safety Rules

- Never commit tokens, PATs, private subscriptions, SSH keys, node credentials, API keys, or machine-private config.
- Do not vendor third-party skills by default; use an explicitly approved,
  deterministic upstream mirror only when the repository rules name the exception.
- Keep root `README.md` human-facing and root `AGENTS.md` agent-facing.
- Keep individual skill folders lean; do not add skill-local README files.
- Never make an agent reconstruct, summarize, or copy fixed output from a Markdown fence. Fixed templates/assets require an executable, idempotent helper and a regression test for fidelity.
- Keep `npx skills add AtticusZeller/skills --list --full-depth` working.

## Common Commands

List remote skills:

```bash
npx skills add AtticusZeller/skills --list --full-depth
```

Install all global and skillset skills, removing copies the manifest moved elsewhere:

```bash
bash scripts/install-skills.sh
```

Install a bundle into a repository:

```bash
bash scripts/install-bundle.sh --list
bash scripts/install-bundle.sh ml --target <repo>
```

Publish:

```bash
git status --short
git add .
git commit -m "Update personal skills"
git push
```

## Completion Criteria

The repository is healthy when local and remote `npx skills add ... --list --full-depth` both discover the personal skills, validation passes, and `scripts/install-skills.sh --dry-run` covers every global and skillset skill.
