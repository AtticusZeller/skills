# Feature Map

`features/README.md` is the index. Each feature gets one file, describing what a user of the
repository does. Here a user is a researcher or engineer running its entry points, not the code
inside it. `scripts/check-verify-skill.sh` enforces the shape.

## What counts as a feature

A feature is an entry point that someone runs and judges by its result. For a research
repository, for example:

- preprocessing a dataset into the training format;
- training: a full run, resuming from a checkpoint, the multi-GPU path;
- evaluation on a benchmark or a held-out split;
- exporting or converting checkpoints;
- serving a policy or model behind its client interface.

For an application, a feature is a user flow in the UI, a CLI command or an API route.

Start with the 3–5 features that matter most. A recipe that drives only one convenient entry
point does not prove the others: list every entry point under `How to reach it`.

## File shape

The file starts with an H1 and one paragraph on the behaviour someone can observe. Then come
exactly four H2 sections, in this order:

1. `Sub-features`: short IDs, one line each.
2. `How to reach it`: every entry point a person uses, such as script, CLI, config switch or
   client call.
3. `Driving it`: starts with its preconditions. Then the steps: each is a bullet starting
   `- **Label.**` with the exact command in backticks, followed by a line starting `Pass:` with the
   observable criterion. Mark any step only a human can run as `(human)`, and repeat it under
   `## Human checks` in `SKILL.md`.
4. `Gotchas`: traps that waste a run or make its result invalid.

Keep implementation details out of the map. Name only entry points, required state, commands,
and observable results.

When a precondition is missing from the baseline, the step reports a failure and the reason goes
under `Gotchas`. Never weaken a step to make it pass.

## Example: a training feature

````markdown
# Train a policy

Training turns a dataset and a config into checkpoints and logged metrics; it can resume from its
own checkpoints.

## Sub-features

- `train-smoke` runs the whole loop on the tiny config.
- `train-overfit` drives one fixed batch to near-zero loss.
- `train-resume` continues from a saved checkpoint with the same step counter.

## How to reach it

- `uv run python -m mypkg.train --config configs/<name>.yaml`
- `bash scripts/launch_multi_gpu.sh <config>` on a GPU host

## Driving it

Preconditions: doctor passes; `data/tiny/` exists; `RUN=verify-$(date +%s)`.

- **Smoke.** `uv run python -m mypkg.train --config configs/tiny.yaml out_dir=runs/$RUN max_steps=20 tracker=offline`
  Pass: exit code 0; `runs/$RUN/metrics.jsonl` has 20 rows with finite `loss`; `runs/$RUN/ckpt/step_20.pt` exists.
- **Overfit one batch.** `uv run python -m mypkg.train --config configs/tiny.yaml out_dir=runs/$RUN-of overfit_batches=1 max_steps=200`
  Pass: final `loss` is below 5% of the first logged `loss`.
- **Resume.** `uv run python -m mypkg.train --config configs/tiny.yaml out_dir=runs/$RUN resume=true max_steps=30`
  Pass: the first new row in `metrics.jsonl` has `step` 21.
- **Full-scale run (human).** On the training host: `bash scripts/launch_multi_gpu.sh configs/full.yaml`
  Pass: validation success rate after 1 epoch is at least the value in the issue.

## Gotchas

- `num_workers>0` with the tiny dataset deadlocks on some hosts; the tiny config sets it to 0.
- The tracker defaults to online; offline mode is required, or the run blocks on login.
````
