# Domain-Agnostic L3 Runtime Verification Menu

Use this menu to choose independent L3 runtime checks on `headRefOid` and report them in `### Runtime L3 Evidence`. Keep every check bounded to the confirmed issue scope and read-only with respect to repository source.

## Universal L3 Bar

Apply these rules to every PR with runtime behavior:

1. **Independent execution**: run L3 yourself on `headRefOid`. Never issue `PASS` or `PASS+NOTES` from PR-pasted logs alone. Only skip re-running when:
   - `patch-id.sh --compare <prior-patch-id>` exits `0` on a clean rebase (`Execution: rebase-carry-forward` with `- rebase_of:`), or
   - the change has no executable runtime surface (`Execution: not-applicable (<reason>)`, e.g., pure documentation or static metadata).
2. **Hard stop when blocked**: if required hardware, services, datasets, credentials, or model weights are unavailable, do **not** issue `PASS` or `PASS+NOTES`. Post `[VERDICT: FAIL]` with `Execution: blocked (<reason>)`, or post `[STOP-THE-LINE]` on the issue if the confirmed contract is unexecutable.
3. **Representative coverage**: go beyond a single trivial happy-path smoke test. Exercise multiple scenarios, edge or failure inputs, seeds, or randomizations matching the change's risk surface.
4. **Quantitative metrics**: record pass/fail counts, key measured outputs, timing or error bounds, and clean post-run teardown.
5. **Inline visual evidence**: whenever runtime output is visually observable (UI, plots, images, depth maps, masks, meshes, 3D projections, rollout frames/videos), capture artifacts, reference them under `- Visuals:` (for example `![caption](./artifact.png)`), and upload them inline with `gh pr comment <pr> -R <owner/repo> --body-file <file> --attach ./artifact.png#caption`. Write `N/A — <reason>` only when output has no visual representation.

## Repo-Specific Skill Priority

If the target repository ships a `verify-<repo>` skill or defines explicit L3 commands in its `AGENTS.md`, run that workflow first and map its observed scenarios, metrics, and captured visuals into `### Runtime L3 Evidence`.

## Domain Option Menu

Select every row that applies to the PR:

| Domain | Representative Coverage | Key Metrics to Record | Expected Visual Evidence |
|---|---|---|---|
| **Frontend / UI / Docs Rendering** | Key routes/views across desktop and narrow viewports; primary interactive flows, empty states, and error states | Console error count, failed network requests, layout/interaction pass count | Inline screenshots or short recordings of rendered states (`--attach ./view.png#caption`) |
| **Backend / API / CLI / Libraries** | Live service or CLI execution across happy paths, invalid/boundary inputs, idempotent reruns, and teardown | Exit codes, HTTP/RPC status codes, payload schema checks, latency or throughput, zero leaked processes | `N/A — non-visual CLI/API output` (or inline plots/reports if generated) |
| **ML / Perception / Data Pipelines** | Real checkpoint weights and multiple representative samples/seeds (never claim L3 pass from stub or random weights unless explicitly scoped) | Accuracy, IoU, loss/error bounds, NaN/Inf count, shape/dtype invariants, throughput | Inline overlays (masks, boxes, depth colormaps, 3D projections, metric plots) |
| **Robotics / Simulation / Control** | Multi-task or multi-scene rollouts across multiple seeds with explicit randomization/perturbation settings and clean teardown | Success rate (`k/n`), step counts, failure-mode breakdown, safety/recovery trigger counts | Inline camera renders, contact sheets, trajectory plots, or rollout videos |
