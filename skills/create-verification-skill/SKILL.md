---
name: create-verification-skill
description: Generate a repository's own verification skill, named verify- plus the repository name, which launches the real entry points, drives each feature the way a user does, and captures evidence; extended for research repositories with tiny-config smoke runs, single-batch overfit, numeric golden checks, GPU and remote hosts, and checks handed to the human. Use for /create-verification-skill, or when a repository has no scripted way to prove that a change works.
disable-model-invocation: true
---

# Create a Verification Skill

A repository needs a scripted way to run its real entry points and prove behaviour. This skill
generates one inside the target repository as `verify-<repo>`. Write it for the next agent, which
will read it cold, in the middle of a task, without ever having seen the repository.

## Where the skill goes

The skill lives at `.agents/skills/verify-<repo>/`, with a relative symlink
`.claude/skills/verify-<repo> -> ../../.agents/skills/verify-<repo>`. Codex, Pi and Antigravity
discover `.agents/skills` natively, and Claude Code reads `.claude/skills` and follows the
symlink, so one copy serves all four. `scripts/scaffold-verify-skill.sh` creates both.

## 1. Survey the repository (read-only)

Answer these questions from the code without changing anything. Ask the human only what you
cannot observe.

- **Surface.** What does someone run? For a research repository: preprocessing, training,
  evaluation, export, serving. For an application: UI, CLI, API. Pick the primary surface and
  list the others.
- **Run.** Find the documented commands, the config system, the environment (uv, conda), and
  the required data and checkpoints with where they come from.
- **Hardware.** What needs a GPU, how much memory it needs, and which hosts. Hosts come from the
  `remote-machines` registry.
- **Drive.** Prefer the repository's existing harnesses: tests, scripts, configs, clients.
  Otherwise use generic ones: a subprocess or PTY for CLIs, HTTP for services, a browser
  automation tool for web UIs.
- **Observe.** What evidence exists: exit codes, logs, metrics files, checkpoints, tracker runs
  in offline mode, response bodies.
- **Isolate.** Can two runs share the machine without colliding on output directories, ports or
  GPUs? If they cannot, the skill says so and refuses to drive a shared instance.

If the checkout does not build or start as it is, record exactly what fails. A skill written
against a broken base teaches wrong steps, so fixing it becomes part of the issue below. If an
irrelevant missing asset blocks startup, the skill may create it, marked as verification
scaffolding, and remove it during cleanup.

## 2. Enter a confirmed issue and worktree

Every write comes after this step: fixing the build, adding a tiny config, scaffolding, filling
the skill. File and confirm an issue through `plan-issue` (or the repository's issue flow) whose
`Change` items are the verification skill and each fix or config the survey showed is needed. Wait
for the human to confirm it, then start its worktree with `ship-issue`. Run everything below
inside that worktree.

## 3. Scaffold

```bash
scripts/scaffold-verify-skill.sh --repo <repo-root> --name <repo>
```

The script writes `SKILL.md`, `agents/openai.yaml` and `features/README.md` from `assets/` and
creates the symlink. Existing files are kept, so a rerun is safe. The generated skill can be
invoked implicitly, so `ship-issue`, `verify-pr` and other agents can reach it by its description.

## 4. Fill every section

Replace every `FILL:` marker with what the survey found. Do not leave placeholders, and give real
commands instead of examples.

- **Launch.** Start from a fresh checkout and an empty output directory: environment sync, data
  and checkpoint fetch, any seed data. State the ready signal. A process that responds is not
  ready until it is usable. For short-lived entry points, launch is setup only.
- **Doctor.** One read-only check, run before the first drive and after any failed drive:
  versions, accelerator visibility, free memory on the target GPU, data paths, git revision, and
  no other run writing to the output directory.
- **Drive.** The shared conventions: run ID, output directory pattern, seeds, tiny-config
  overrides, how remote runs start. The per-feature recipes go in `features/`.
- **Evidence.** Capture the command, the exit code, the output, and the resulting state, not
  only a final screen or number. Verify side effects (files written, rows inserted, checkpoints
  saved) with a second read-only view. Use mocks only where a production boundary already
  isolates the external system. For a dry-run or test mode, observe what it actually skips
  instead of trusting its name.
- **Cleanup.** Stop only what this run started (PIDs, tmux sessions, remote jobs you own), never
  by process name. Remove scratch state. Evidence survives cleanup, in the one location the skill
  names.
- **Helpers.** Every script the skill ships is executable, and its invocation appears in
  `SKILL.md`.
- **Human checks.** Each check needs the command, the machine it runs on, the pass criterion,
  and what to post back.

For research repositories, put the checks in
[references/research-checks.md](references/research-checks.md) into the feature recipes: a
tiny-config smoke run, a single-batch overfit, numeric golden checks, GPU and remote hosts
through `remote-machines`, and checks handed to the human.

## 5. Seed the feature map

Add one file under `features/` for each of the top 3–5 features and link each from the index.
The shape and a research example are in [references/feature-map.md](references/feature-map.md).
Every drive step pairs a command with a `Pass:` criterion.

## 6. Prove it before handing it over

1. Run `scripts/check-verify-skill.sh <repo-root>/.agents/skills/verify-<repo>` and fix every
   problem it reports.
2. Follow the generated skill end to end once: launch, doctor, drive one mapped feature, capture
   evidence, clean up.
3. Confirm that the evidence still exists at the named location after cleanup.
4. If a run fails, run the generated cleanup before retrying, so that failed attempts do not
   leave processes, GPU memory or ports behind.

When the proof runs on a remote host, commit the skill and the fixes it needs to the task branch
first. `remote-machines` ships commits only, so push them with `scripts/remote git`, then run
there.

A generated skill that was never run is a draft. If you proved it somewhere other than the real
target, for example on CPU instead of the GPU host, or on a local stand-in for the remote
machine, list every step the stand-in did not exercise. Those steps stay unverified until a run
on the real target covers them, and they belong under `Human checks` when only the human can run
them.

## 7. Deliver

Commit the generated skill on the issue's task branch and continue with `ship-issue` (local checks
and draft pull request) and `verify-pr` (independent verification and review). Until a maintenance
skill exists, the change that alters a feature also updates that feature's map file.

---

Adapted from `pstack/skills/create-verification-skill` in [cursor/plugins](https://github.com/cursor/plugins) (MIT License, Copyright (c) 2026 Lauren Tan).
