---
name: create-verification-skill
description: Generate a repository's own verification skill, named verify- plus the repository name, that launches the real entry points, drives core user-visible features, and captures durable evidence. Use for /create-verification-skill or when a repository has no scripted way to prove a change works.
disable-model-invocation: true
---

# Create a Verification Skill

Give a repository a repeatable way to launch its real entry points and prove behavior. This skill
generates `verify-<repo>` for a cold reader who has never seen the repository.

## Layout

Write the skill at `.agents/skills/verify-<repo>/` (discovered natively by Codex, Pi, and
Antigravity) with a relative symlink `.claude/skills/verify-<repo> -> ../../.agents/skills/verify-<repo>`
for Claude Code. `scripts/scaffold-verify-skill.sh` creates both.

## 1. Survey the repository (read-only)

Answer from the code without modifying anything; ask the human only what you cannot observe:

- **Surface:** primary and secondary user entry points (CLI, API, UI, scripts).
- **Run:** documented commands, environment setup, configuration, and seed or fixture data.
- **Drive:** prefer existing harnesses (tests, scripts, clients); fall back to CLI subprocess/PTY,
  HTTP requests, or browser automation.
- **Observe:** durable evidence (exit codes, logs, output files, response bodies, persisted state).
- **Isolate:** whether concurrent runs collide on ports, temp dirs, or state; if so, refuse to
  drive a shared instance.

Record any build or startup failure on the base checkout so the issue below fixes it first.

## 2. Confirm issue and enter worktree

Do not write files before this step. File and confirm an issue through `plan-issue` (or the
repository's issue flow) covering `verify-<repo>` and any base fixes from the survey. Once
confirmed, create its task worktree with `ship-issue` and work there.

## 3. Scaffold and fill

Run `scripts/scaffold-verify-skill.sh --repo <repo-root> --name <repo>`. Reruns keep existing
files intact. The generated skill allows implicit invocation so `ship-issue`, `verify-pr`, and
other agents can discover it. Replace every `FILL:` marker with real commands:

- **Launch:** fresh-checkout setup, dependencies, seeds, and the real usable-ready signal.
- **Doctor:** one read-only preflight check (versions, paths, git revision, clean target state),
  run before the first drive and after any failure.
- **Drive:** shared conventions (run ID, isolated output path, flags); per-feature recipes go in
  `features/`.
- **Evidence:** command, exit code, output, and a second read-only check of side effects, stored in
  one git-ignored location that survives cleanup. Observe what any dry-run skips instead of trusting
  its name.
- **Cleanup:** stop only processes or sessions this run started (never kill by process name) and
  remove scratch state while keeping evidence intact.
- **Helpers:** list every executable script in `scripts/` with its exact invocation, or `none`.

## 4. Seed the feature map

Add 3–5 core features under `features/` and link every file from `features/README.md`, following
[references/feature-map.md](references/feature-map.md) (4 ordered H2 headings, concrete steps, and
observable pass criteria).

## 5. Prove and deliver

1. Run `scripts/check-verify-skill.sh <repo-root>/.agents/skills/verify-<repo>` and fix all issues.
2. Execute one full pass end to end: launch, doctor, drive one mapped feature, capture evidence,
   and clean up; confirm evidence still exists after cleanup. Run cleanup before retrying failures.
3. A skill never run is a draft. Explicitly report any step not exercised on the real target.
4. Commit on the issue's task branch and continue with `ship-issue` and `verify-pr`. Updates that
   change a feature also update its feature map file.

---

Adapted from `pstack/skills/create-verification-skill` in [cursor/plugins](https://github.com/cursor/plugins) (MIT License, Copyright (c) 2026 Lauren Tan).
