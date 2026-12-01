# Research Repository Checks

These checks are written into the feature recipes of a verification skill for a training or
evaluation codebase. They run the real entry points, so they are L3 (runtime) in the L1–L5
verification layers. Checks only a person can run are L5.

## Tiny-config smoke run

Run the whole pipeline through the real entry point in minutes:

- Use a committed tiny config, or overrides that shrink the run: a handful of steps, batch size
  1–4, `num_workers=0`, small model dimensions where the architecture allows it, a small fixed
  data subset, a fixed seed, and the experiment tracker offline or disabled.
- Write output to a fresh directory per run.
- Pass: exit code 0, the expected artifacts exist (checkpoint, metrics file, logs), every logged
  loss is finite, and the step count matches.
- If the repository has no tiny config, adding one is a `Change` item of the confirmed issue
  (`plan-issue`), made in its `ship-issue` worktree.

## Single-batch overfit

Train on one fixed batch until the loss is near zero. This shows that gradients reach the
parameters that matter, and that the loss, labels and masking agree.

- Fix the seed, disable augmentation and dropout if the code allows it, and use a constant
  learning rate.
- Pass: the final loss is below a stated fraction of the initial loss, for example 5%, within a
  stated number of steps. Record both numbers.
- Run it on CPU when the model fits there, so that it needs no GPU.

## Numeric golden checks

Compare the output for a fixed input against a stored reference:

- Choose the quantity: model outputs for a fixed input, a metric on a fixed tiny split, or a
  preprocessing result.
- Store the golden values in the repository, small enough to review. Record the seed, device,
  dtype, and the package versions that affect numerics, such as torch and CUDA.
- Compare with an explicit tolerance (`torch.testing.assert_close` with `rtol` and `atol`
  stated). Exact equality is right only for integer or discrete outputs.
- Prefer CPU in float32, with deterministic algorithms where the framework offers them. GPU
  results can differ between runs. If a GPU golden check is needed, give it its own tolerance and
  state the reason.
- Regenerating golden values changes the pass criterion, so it needs the human's approval and a
  stated reason in the pull request.

## GPU and remote hosts

When a step needs a GPU or a specific machine, use the `remote-machines` skill:

- Read the registry entry for the host before connecting.
- Use `scripts/remote probe <alias> gpu` as part of the doctor.
- Use `scripts/remote run` for short commands and `scripts/remote job` for long ones, in your
  own work copy shipped with `scripts/remote git`. It ships commits only: commit to the task
  branch before you push and run.
- Never stop or reuse jobs you did not start. Copy evidence back to the local evidence location,
  or record its remote path.
- Ask before any state-changing action on a machine registered as `risk: high`.

Write the host alias as a parameter of the recipe, not as a fixed value, so the recipe still
works when the host changes.

## Checks handed to the human

Some checks no agent can run, such as a real robot, a multi-day training run, or a qualitative
judgment of samples. Write each one as:

- the command and the machine it runs on;
- the pass criterion, stated as something observable;
- what to post back: a number, a file or a short video, and where to post it.

These go under `## Human checks` in the generated `SKILL.md`, and into the issue (`plan-issue`) as
`(L5)` `Verification` items, checked during `verify-pr`. Never report a command you only supplied
as a check that passed.
