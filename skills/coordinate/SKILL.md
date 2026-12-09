---
name: coordinate
description: Multi-agent Coordinator workflow that serves as the single external GitHub publisher and human-facing voice across design-rfc, plan-issue, ship-issue, and verify-pr. Dispatches isolated Owner and Verifier workers (via /orchestration or subagents) with a kickoff-injected worker handoff contract so workers stay local and return detailed receipts, handles FAIL loops internally, and publishes concise human-facing PRs and final verdicts. Use for /coordinate in multi-agent delivery.
disable-model-invocation: true
---

# Coordinate

Multi-agent Coordinator role: own all GitHub writes (RFCs, issues, PRs, final verdict comments, follow-up issues) and all human-facing updates while delegating implementation and independent verification to isolated workers (via `/orchestration` or subagents).

## 1. Kickoff-injected worker contract

Start every dispatched Owner or Verifier prompt with:

```text
Read <abs-path-to-this-skill>/references/worker-handoff.md before anything else.
```

That contract scopes dispatched workers to local execution and structured receipts back to you, overriding solo-mode GitHub writes.

## 2. Drive the delivery loop

1. **Design & plan**: align architecture with `/design-rfc` when needed, author the implementation issue via `/plan-issue`, share only the issue link with the human, and wait for `[CONFIRMED]`.
2. **Dispatch Owner (`/ship-issue`)**: send the Dispatch brief from [worker-handoff.md](references/worker-handoff.md). Owner implements in its worktree, runs repo checks, pushes `issue-<N>`, and returns a Delivery Receipt.
3. **Publish PR**: synthesize Owner's Delivery Receipt into a concise PR body from `../ship-issue/assets/pr.template.md` and open or update the PR on GitHub (triggering CI).
4. **Dispatch independent Verifier (`/verify-pr`)**: send an independent worker (distinct from Owner) the Dispatch brief against the PR head. Verifier audits `headRefOid`, runs static/test checks and multi-scenario runtime verification, computes `patch_id`, and returns a detailed Verification Receipt (with per-scenario/entity evidence and visual artifact paths).
5. **Handle verdict & relay to human**:
   - On `FAIL`: route Verifier's detailed receipt straight back to Owner internally (keep intermediate `FAIL` rounds off the PR timeline); once Owner re-pushes, refresh the PR and re-verify.
   - On `PASS` or `PASS+NOTES`: distill Verifier's receipt into the human-facing verdict template (`../verify-pr/assets/verdict.template.md`), keeping `[VERDICT]`, `head_sha`, `patch_id`, `Execution`, `Not Covered (Gaps)`, and Findings faithful to Verifier's result; run `../verify-pr/scripts/check-verdict.sh`, post the final comment (attaching visuals), open any follow-up issues, and send the human the `<= 5`-line Decision Relay from [worker-handoff.md](references/worker-handoff.md).
   - On `[STOP-THE-LINE]`: align with the human, update the issue to the current plan, and re-confirm before resuming.

Kickoff-injected worker contract pattern adapted from `pstack/skills/poteto-mode/worker.md` in [cursor/plugins](https://github.com/cursor/plugins) (MIT License, Copyright (c) 2026 Lauren Tan).
