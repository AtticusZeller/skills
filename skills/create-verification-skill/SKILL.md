---
name: create-verification-skill
description: Generate a repository-local runtime verification skill that runs real scenarios, saves evidence, and lets another agent diagnose failures after cleanup. Use for /create-verification-skill or when a repository lacks scripted runtime verification.
disable-model-invocation: true
---

# Create a verification skill

## 1. Survey the repository and confirm scope

Inspect the real entry points, isolation requirements, startup failures, and saved records without changing files. Use [runtime evidence by application](references/runtime-surfaces.md) to check what a reader can learn after shutdown.

- Prefer existing commands, reports, test drivers, or queries that work offline. Document them directly.
- If readers must repeatedly join files by hand, add an executable query tool and regression tests in the target repository. Keep parsing code out of the skill text.
- If the application never records a necessary fact, describe the gap and propose a separate issue. Leave application code unchanged.

Ask only about facts you cannot observe. File a `/plan-issue` contract for `verify-<repo>`, any startup fixes, and any query tooling. Wait for `[CONFIRMED]`, then work in the `/ship-issue` worktree.

## 2. Write `verify-<repo>`

Create `.agents/skills/verify-<repo>/SKILL.md` with a matching `name` and a `description` for discovery by `ship-issue` and `verify-pr`. Enable implicit invocation in `agents/openai.yaml`. Link `.claude/skills/verify-<repo>` to `../../.agents/skills/verify-<repo>`.

Give runnable commands for each step:

1. **Launch.** Specify the host, isolated environments, startup order, and readiness signals. Check that the running code or binary matches the checkout.
2. **Doctor.** Check versions, assets, disk space, GPU availability, ports, and exclusive locks without changing state. Run `doctor` before scenarios and after a failure.
3. **Scenarios.** Separate author regressions from verifier probes for uncovered paths, boundaries, and held-out tasks. Use `scenarios/*.md` only for multiple suites.
4. **Evidence.** Archive raw metrics, logs, side-effect checks, and relevant visuals or traces in one ignored directory. Map each scenario and `head_sha` to its artifacts. Redact credentials and private data.
5. **Cleanup.** Stop only processes this run started, by PID. Check for leftover processes, ports, and scratch files. Preserve the archive.
6. **Offline diagnosis.** Provide read-only commands for each step below. No step may start a service, perform an action under test, or trigger a retry.
   1. List saved runs and select one by ID, even if its summary is missing.
   2. Show the revision, scenario, inputs, process status, and task outcome. Distinguish a failed query from a failed task or missing evidence.
   3. Trace the failed call to raw events. Show the last good step, retries, recoveries, and the first unrecovered failure. Link inner and outer statuses.
   4. Identify what the records cannot establish and the smallest check that could resolve each gap. Do not run those checks.

Use machine-readable results for batches and nested calls. Cite relative paths or event IDs so readers can open large artifacts on demand.

## 3. Prove the skill works after shutdown

Launch the application, run `doctor`, exercise representative scenarios, and clean up. Verify that the archive survives. Include the [failure cases](references/runtime-surfaces.md#failure-cases) that apply to the repository.

Give a fresh agent only the generated skill, the archive, and access to the documented offline commands. Require the agent to trace the failure across components and identify where the evidence ends. A new analysis script or a rerun invalidates the check. Keep the actual commands, evidence locations, and observations for both passed and failed checks.

Report untested cases and distinguish stand-ins from live hardware results. Deliver via `/ship-issue` and `/verify-pr`.

---

Adapted from `pstack/skills/create-verification-skill` in [cursor/plugins](https://github.com/cursor/plugins) (MIT License, Copyright (c) 2026 Lauren Tan).
