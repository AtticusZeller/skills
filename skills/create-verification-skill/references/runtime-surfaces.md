# Runtime Verification Surfaces

Pick every row that fits the repository or PR (prefer target-repo `verify-<repo>` or `AGENTS.md`
runtime commands first). Exercise representative coverage — never one trivial happy path — and attach
observable visuals inline in PR verdicts via `--attach <file>#<alt>` (`N/A — <reason>` only when
non-visual).

| Surface | Launch & Isolation | Drive & Coverage | Metrics & Artifacts | Cleanup & Hygiene |
|---|---|---|---|---|
| **Robotics / Simulation** | Remote GPU/local host, isolated venvs per stack, multi-service startup & real ready signals (scene/health/handshake), `module.__file__` staged-code check, exclusive GPU/port reservation | Multi-task/scene rollouts across multiple seeds with randomization; privileged vs non-privileged & invalid-arg negative paths (zero state corruption) | Success rate (`k/n`), steps, failure/abort counts, `NaN/Inf=0`, physical/cross-camera error; RGB/depth renders, decoded MP4 frames, trace `events.jsonl` | Kill by PID only (never `pkill python`); verify 0 GPU procs (`nvidia-smi`), ports free, `/tmp` removed, evidence preserved |
| **ML / Perception / Data** | Locked env, real weights (no stubs unless scoped), seed & device pinning | Representative samples/seeds including edge/empty inputs and protocol boundaries | Accuracy/error bounds, `NaN/Inf=0`, shape/dtype, latency; mask/box/depth/3D overlays or plots | Stop spawned workers by PID; clear temp caches; keep artifact plots |
| **Backend / API / CLI** | Dedicated port & temp data dir, migrations/seeds complete before ready | Existing harnesses first, else subprocess/PTY or HTTP/RPC client; happy, invalid, boundary, idempotent rerun | Exit/status codes, response schema, persisted side effects, latency (`N/A — non-visual` unless charts) | Stop started PIDs; verify 0 leaked procs/ports; keep evidence logs |
| **Frontend / UI** | Dedicated port & clean browser profile | Existing Playwright/Cypress first, else browser/CDP with stable handles (ARIA, `data-testid`, routes — not coordinates); desktop + narrow, interactive/empty/error flows | Zero console/network errors, pass counts, verified DOM/backend state; inline screenshots or recordings | Close started browser/server PIDs; preserve screenshots/recordings |

## Non-negotiable proof rules

- **Real user path only:** never drive internal setters or test-only backdoors; verify side effects
  with a second read-only check rather than trusting exit codes or dry-run names.
- **Explicit gap disclosure:** separate offline mock runs from live GPU/hardware proof, and list
  every setup step skipped by a stand-in environment (container, local mock, alternate sim version).
