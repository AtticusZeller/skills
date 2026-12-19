# Runtime evidence by application

Use the runtime commands in `verify-<repo>` or `AGENTS.md` first. Exercise each applicable row through real user entry points, not internal setters or test backdoors. Check side effects with a second read-only query, even when the command reports success or claims a dry run.

| Application | Launch and isolation | Representative scenarios | Minimum evidence for offline diagnosis |
|---|---|---|---|
| Robotics or simulation | Isolate each stack. Reserve the GPU and ports. Check `module.__file__` and each service handshake. | Vary tasks, scenes, seeds, and access privileges. Check that invalid arguments leave state unchanged. | Link each rollout and step to the service reply, state change, and relevant RGB, depth, or video frame. Record successes out of attempts, steps, aborts, nonfinite values, and physical or camera error. |
| Models or data pipelines | Pin the environment, real weights, seed, and device. | Include edge cases, empty inputs, and protocol boundaries. | Link sample IDs and processing stages to shapes, types, nonfinite values, latency, error bounds, and relevant plots or overlays. Keep individual outcomes behind aggregate scores. |
| Command line or backend | Use temporary data and a dedicated port where needed. Finish migrations and seeding before readiness checks. | Drive the existing client or test driver through valid, invalid, boundary, and idempotency checks. | Link each invocation to its exit code, request and response status, schema check, latency, and persisted effect. Keep the underlying error when a client translates it. |
| Browser | Use a clean profile and a dedicated port. Prefer existing browser tests and stable selectors over coordinates. | Exercise interactive, empty, and error states at desktop and narrow widths. | Link actions to console or network errors, requests, and screenshots or recordings. Retain pass counts and compare the rendered state with the backend state. |

After cleanup, check that workers, browsers, and servers have exited. Verify that reserved ports and devices are free. For GPU runs, check `nvidia-smi`. Keep the evidence outside temporary data and caches.

Attach visual proof inline in PR verdicts with `--attach <file>#<alt>`. For nonvisual results, give `N/A` and the reason. List setup steps a stand-in skipped.

## Failure cases

Use these cases to check the offline commands against saved records. Follow the same call across attempts and components. Event order alone does not establish cause.

| Saved record | What the reader should conclude |
|---|---|
| A prerequisite check returns nonzero. The caller takes an allowed fallback and continues. | Cite the branch and the next successful step. The check did not stop the task. |
| An attempt fails, then a retry of the same call succeeds. | Mark the failure as recovered. Look for a later unrecovered failure before assigning a cause. |
| A client reports a generic error after a nested call throws. The query exits successfully. | Cite both events and their link. Report the underlying exception separately from the client error. The query status describes only the read. |
| A process stops before it writes a summary. | Find the last confirmed step in the partial trace. Report the outcome as unknown unless other evidence proves it. Identify the missing record that would settle it. |
