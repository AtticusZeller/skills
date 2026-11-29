---
name: verify-{{REPO}}
description: "FILL: name the repository, its main entry points (for example train, eval, serve), where it runs (CPU, local GPU, a remote host alias), and when to reach for this skill: proving that a change works by running the real entry points."
---

# Verify {{REPO}}

FILL: one paragraph on what this skill proves, on which machine, and how long a full pass takes.

Read [features/README.md](features/README.md) before driving anything. It holds the baseline
state and the list of features; each feature file is the recipe for that feature.

## Launch

FILL: the exact commands, from a fresh checkout and an empty output directory, that bring the
environment to a usable state: environment sync, data or checkpoint fetch, migrations or seed
data. State the ready signal (a log line, a file, a prompt). For short-lived entry points, launch
is environment setup only; each drive is its own process.

## Doctor

FILL: one read-only command or short list that answers "is this environment worth driving?":
interpreter and key package versions, accelerator visibility, free memory on the target GPU or
host, data and checkpoint paths present, git revision, and no other run writing to the output
directory. Run it before the first drive and after any failed drive.

## Drive

FILL: the conventions every feature recipe follows: the run ID, the output directory pattern,
seed and determinism flags, tiny-config overrides, and how remote runs are started. Feature
recipes live in `features/`.

## Evidence

FILL: what each proof captures (command, exit code, stdout and stderr, metrics file, produced
artifacts, a second read-only view of anything written) and the one location where evidence is
kept. That location survives Cleanup and is ignored by git.

## Cleanup

FILL: how to stop what this run started (PIDs, tmux sessions, remote jobs you own) and remove
scratch outputs, without touching evidence or anything you did not start. Never kill by process
name.

## Helpers

FILL: each script in `scripts/` with its exact invocation, or "none".

## Human checks

FILL: checks an agent cannot run (real hardware, long training, visual or qualitative judgment),
each with the command, where to run it, the pass criterion, and what to post back. Write "none"
if there are none.
