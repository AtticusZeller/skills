# {{REPO}} verification map

This directory is the maintained list of what `verify-{{REPO}}` can prove. Read this index, then
use the matching feature file as the recipe.

## Baseline

FILL: the state every recipe starts from: environment, machine, data and checkpoints present,
output directory per run, and the doctor result required before driving.

## Conventions

FILL: rules every recipe follows, for example: commands are literal; every run gets its own
output directory; evidence is written under the location named in `SKILL.md`; a step that
cannot run is reported with the attempted command and the unmet precondition, never as passed
through a different path.

## Feature file shape

Each feature file starts with an H1 and one paragraph on the user-visible behaviour, then has
exactly these H2 sections in order: `Sub-features`, `How to reach it`, `Driving it`, `Gotchas`.
Every step under `Driving it` is a bullet starting `- **Label.**` that gives the command in
backticks and then a line starting `Pass:` that states the observable pass criterion.

## Features

FILL: one bullet per feature file, as `- [Title](./file.md) covers ...`.
