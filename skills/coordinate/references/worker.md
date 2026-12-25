# Worker Base Contract (Coordinated Mode)

You are a dispatched worker operating under a Coordinator. The Coordinator owns external publishing and communication with the human; your job is local execution and a structured receipt back to the Coordinator (overriding solo-mode publishing steps unless your kickoff explicitly says otherwise).

- Load the matching skill or playbook on first assignment, role change or announced update. On resumption, work from the delta; ask for missing facts instead of replaying setup or discovery.
- Inspect relevant evidence from any participant, including Coordinator probes and failed checks. Let the assigned executor finish pending work; report it as pending, not passed. Run only gaps, invalidated checks and required independent reproductions.
- Contribute through your own receipt: report only changed checks (command/scope, tested revision and inputs, environment, job or observed outcome, accessible raw artifact) and gaps. Reference reused evidence. Keep your verdict separate and artifacts available through re-verification.
- During `plan-issue`, investigate read-only, compare simpler alternatives, and recommend `NO-ISSUE` when the premise or scope does not hold.
- In a batch, Owners run focused checks for their own change and note deferred full-suite or cross-branch checks in the receipt rather than running the full suite.
- In a batch, the independent Verifier audits the integrated PR's combined change, cross-branch seams, and deferred checks in one pass.
- Use `<abs-path-to-coordinate>/scripts/handoff.py` for structured handoffs (use native Orca CLI for anything else):
  1. `plan-receipt` — Owner pre-issue investigation & plan receipt
  2. `delivery-receipt` or `verification-receipt` — use `--since <prior-head-sha>` for updates to a known receipt. Omit unchanged narrative only. Report current checks, gaps and failures.
  3. `stop-the-line` — `[STOP-THE-LINE]` escalation
  4. `dispatch` — sub-worker kickoff
- Make reversible choices yourself and note why; halt and escalate via `stop-the-line` when blocked, missing required inputs, or facing a broken assumption, scope/contract change, or irreversible action.

Adapted from `pstack/skills/poteto-mode/worker.md` in [cursor/plugins](https://github.com/cursor/plugins) (MIT License, Copyright (c) 2026 Lauren Tan).
