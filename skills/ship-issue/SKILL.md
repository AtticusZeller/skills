---
name: ship-issue
description: Implement a confirmed GitHub issue in a dedicated worktree and drive one pull request (or pushed branch receipt when dispatched under /coordinate) to ready state. Creates branch issue-N and worktree via start-task.sh, runs repo baseline checks silently, opens a concise architecture-level PR summary in solo mode, and babysits CI. Use for /ship-issue on a confirmed issue.
disable-model-invocation: true
---

# Ship Issue

**1 issue = 1 owner = 1 pull request.** Implement a confirmed issue in a dedicated worktree, pass repo gates, and deliver one ready PR (under `/coordinate`, return a Delivery Receipt instead of writing to GitHub). Leave merging, issue edits, and closing to the human.

## 1. Check entry gate and create worktree

Fetch the issue via `gh`; proceed when `OPEN`, `[CONFIRMED]`, and free of open `[STOP-THE-LINE]` (otherwise hand back to `/plan-issue` or the human). Create/reuse the worktree and fetch the PR template:

```bash
bash <this-skill>/scripts/start-task.sh <issue> [--repo owner/repo] [--dir path] [--base branch]
bash <this-skill>/scripts/start-task.sh --template
```

Work strictly inside the printed `worktree`.

## 2. Implement and escalate broken assumptions

- Implement the confirmed scope in the owning modules and cover realistic behavior.
- If an assumption fails, a contract is undefined, or base changes invalidate the plan, halt affected items and escalate with `[STOP-THE-LINE]` (blocked items, observed evidence, options).
- Before final verification, simplify only code, prompts, and docs you authored for this change where it clearly reduces reader load (`/principle-minimize-reader-load`): remove unnecessary nesting or cross-section duplication, converge each file to its role by citing rather than copying facts owned elsewhere, favor explicit clarity over brevity, and preserve behavior exactly.

## 3. Run baseline gates silently

Collect the evidence required by the issue's Verification section on the final implementation. Cover target-repo `AGENTS.md` gates (or the issue's narrowed scope) in order, stopping at the first failure. Credit matching evidence on the final tree; run uncovered gates. Keep raw results with the command or scenario, revision, environment and outcome for review. Bind runtime artifacts to a clean `head_sha`. In the PR, summarize passing gates as `Repo checks: PASS` and put failures, deviations or narrowing under `## Risks / Not Proven`.

Optional repo hooks (skip if absent): `repo-docs` (sync allowlisted docs and check in the final commit); `show-me-your-work` (keep `decisions.tsv` local and distill `## Decisions` / `## Attention` into the PR body).

## 4. Push, publish PR (solo mode), and answer verification

1. Push `issue-<N>`. In solo mode, open/update the PR from the verbatim template—filling `## Summary` as a concise human-review walkthrough (changed modules, core design/flow, and review focus)—mark ready, rebase onto base if required, babysit CI to green, and refresh `Head SHA` after every push.
2. On `/verify-pr` findings, resolve substantiated defects at their root and add regression coverage for real repros; challenge unsupported or out-of-scope requests with evidence, escalate contract changes to the human, re-run affected gates, push, and reply in 3–5 lines (status, PR link, head SHA, risks/gaps).
