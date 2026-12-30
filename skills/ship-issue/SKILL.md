---
name: ship-issue
description: Implement authorized work from an open GitHub issue in its dedicated worktree, verify the final change and prepare a PR or delivery receipt. Use for /ship-issue or Issue delivery.
disable-model-invocation: true
metadata:
  requires: principle-minimize-reader-load
---

# Ship Issue

Each implementation issue has one Owner. Work in its dedicated checkout and pass the assigned gates. In solo mode, deliver one ready PR per issue. Under `/coordinate`, return a Delivery Receipt for integration. Leave Issue updates to the planning agent or Coordinator. Merge only with user authorization.

## 1. Check entry gate and create worktree

For authorized implementation, run `start-task.sh` once to read the Issue and prepare its checkout. It requires an open, non-RFC Issue with no unresolved `[STOP-THE-LINE]`. Use the Issue as context within the requested scope. For fixes, refresh state and reuse the checkout.

```bash
bash <this-skill>/scripts/start-task.sh <issue> [--repo owner/repo] [--dir path] [--base branch]
```

Work strictly inside the printed `worktree`.

## 2. Implement and escalate broken assumptions

- Implement the authorized scope in the owning modules and cover realistic behavior.
- If an assumption fails, a contract is undefined, or base changes invalidate the plan, halt affected items and escalate with `[STOP-THE-LINE]` (blocked items, observed evidence, options).
- Before final verification, simplify only code, prompts, and docs you authored for this change where it clearly reduces reader load (`/principle-minimize-reader-load`): remove unnecessary nesting or cross-section duplication, converge each file to its role by citing rather than copying facts owned elsewhere, favor explicit clarity over brevity, and preserve behavior exactly.

## 3. Verify the final tree

Cover the issue's Verification criteria and applicable `AGENTS.md` gates in order. Credit matching results from any executor, run only gaps and required independent checks, and stop at the first failure. Keep raw results with the command or scenario, revision, environment and outcome for review. Bind runtime artifacts to a clean `head_sha`. In the PR, summarize passing gates as `Repo checks: PASS` and put failures, deviations or narrowing under `## Risks / Not Proven`.

Optional repo hooks (skip if absent): `repo-docs` (sync allowlisted docs and check in the final commit); `show-me-your-work` (keep `decisions.tsv` local and distill `## Decisions` / `## Attention` into the PR body).

## 4. Push, publish PR (solo mode), and answer verification

1. Push `issue-<N>`. In solo mode, open/update the PR from the verbatim template (`bash <this-skill>/scripts/start-task.sh --template`)—filling `## Summary` by decision topics (optional compact Mermaid diagram for structural/flow changes, plus one-sentence Idea and plain-spoken Verification bullets) and validating it with `bash <this-skill>/scripts/start-task.sh --check <pr-body-file>`—mark ready, rebase onto base if required, babysit CI to green, and refresh `Head SHA` after every push.
2. On `/verify-pr` findings, use a verified failure on the current inputs as the pre-fix reproduction. Fix the cause, add regression coverage and check the affected paths once on the fixed version. Push and return the delta, head and evidence. Dispute unsupported findings with evidence; escalate contract changes.
