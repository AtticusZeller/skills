# L3 Runtime Verification Menu

Pick every row that fits the PR (prefer repo `verify-<repo>` or `AGENTS.md` L3 commands first). Exercise representative coverage—never one trivial happy path—and attach inline visuals via `--attach <file>#<alt>` whenever runtime output is observable (`N/A — <reason>` only if non-visual).

| Domain | Representative Coverage | Key Metrics | Visual Evidence |
|---|---|---|---|
| **Frontend / UI** | Key routes, desktop + narrow viewports, interactive/empty/error flows | Console/network errors, pass counts | Inline screenshots or recordings |
| **Backend / API / CLI** | Live happy, invalid, boundary, idempotent rerun, and teardown paths | Exit/status codes, schema, latency, 0 leaked procs | `N/A — non-visual` (or charts) |
| **ML / Perception / Data** | Real weights across representative samples/seeds (no stubs unless scoped) | Accuracy/error bounds, NaN/Inf=0, shape/dtype | Mask/box/depth/3D overlays or plots |
| **Robotics / Simulation** | Multi-task/scene rollouts across multiple seeds with explicit randomization + cleanup | Success rate (`k/n`), steps, failure/recovery counts | Camera renders, contact sheets, trajectories |
