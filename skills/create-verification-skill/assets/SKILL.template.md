---
name: verify-{{REPO}}
description: "FILL: name the repository, its main entry points (CLI, API, UI, or scripts), where it runs, and when to use this skill to prove a change works."
---

# Verify {{REPO}}

FILL: one paragraph on what this skill proves, its target environment, and typical runtime.

Read [features/README.md](features/README.md) before driving anything. It lists the baseline state
and links every feature recipe.

## Launch

FILL: exact commands from a fresh checkout to reach a usable state (dependency sync, build,
migrations, or seed data) and the ready signal. For short-lived entry points, launch is setup only.

## Doctor

FILL: one read-only preflight check answering whether the environment is ready (tool versions,
required paths, git revision, no conflicting process or dirty output path). Run before the first
drive and after any failed drive.

## Drive

FILL: shared conventions every feature recipe follows (run ID, isolated output directory, common
flags). Per-feature recipes live in `features/`.

## Evidence

FILL: what each proof captures (command, exit code, output, and a second read-only check of side
effects) and the single git-ignored location where evidence is stored and survives Cleanup.

## Cleanup

FILL: how to stop only processes or sessions this run started and remove scratch state without
touching evidence or unrelated processes. Never kill by process name.

## Helpers

FILL: each executable script in `scripts/` with its exact invocation, or "none".
