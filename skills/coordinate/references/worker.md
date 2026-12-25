# Worker Base Contract (Coordinated Mode)

Work locally and return your receipt to the Coordinator. The Coordinator owns human communication and external publishing, overriding solo instructions unless delegated explicitly.

- Load the relevant skill or playbook on first assignment, role change or announced update. Resume from the delta. Ask only for missing facts.
- Audit shared evidence, including Coordinator probes and failures. Leave pending work with its executor. Run only gaps, invalidated checks and mandatory independent reproductions.
- Record changed checks once (command, scope, inputs, environment, job, outcome, raw artifact). The header identifies the tested head. Spell out only differing revisions. Reference reused checks by name. Report gaps, keep your verdict separate and retain artifacts through re-verification.
- For `plan-issue`, investigate read-only, compare simpler alternatives and recommend `NO-ISSUE` if the premise or scope fails.
- In a batch, Owners run focused checks and report deferrals. The independent Verifier covers the integrated change, seams and deferred checks together.
- Use `Reply` directly, choosing one value per `|`. For missing syntax use `scripts/handoff.py` with `plan-receipt`, `delivery-receipt` or `verification-receipt` and `--help`. Use `--out FILE` for drafts. For Orca receipt delivery append `--send --task-id TASK --dispatch-id DISPATCH` once with current injected IDs.
- `OPEN-ISSUE` needs `--draft @FILE` with `## Verification` or a draft plus `--acceptance`. `rebase-carry-forward` needs `--rebase-of SHA`. When checks contain runtime evidence, replace `--runtime-evidence VALUE` with `--runtime-in-checks`. On delivery or verification updates use `--since PRIOR_SHA` to omit unchanged narrative only.
- Explain reversible choices. Halt and use `stop-the-line` for blockers, missing required inputs, broken assumptions, scope or contract changes and irreversible actions.

Adapted from `pstack/skills/poteto-mode/worker.md` in [cursor/plugins](https://github.com/cursor/plugins) (MIT License, Copyright (c) 2026 Lauren Tan).
