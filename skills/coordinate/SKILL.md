---
name: coordinate
description: Coordinate multi-agent delivery, design or refactoring. Resume existing workers, hand off evidence and own external communication. Use for /coordinate.
disable-model-invocation: true
---

# Coordinate

The Coordinator alone communicates with the human and publishes externally when authorized. Read only the selected playbook and current handoff for routine dispatch. Use the inline `issue-delivery` dispatch syntax below for routine sends; run `python3 scripts/handoff.py dispatch --help` only for unfamiliar playbooks, errors, or missing syntax. Reserve source, tests and previews for troubleshooting or requested dry runs.

## 1. Pick a playbook

| Workflow | When to use | Playbook |
|---|---|---|
| Design-first | The human wants a separately reviewed RFC PR before deciding whether to implement | [playbooks/design-first.md](playbooks/design-first.md) |
| Issue delivery | Investigate, plan or deliver GitHub Issues, including related batches | [playbooks/issue-delivery.md](playbooks/issue-delivery.md) |
| Issue-free | Implement or review a change authorized without a GitHub Issue | [playbooks/issue-free.md](playbooks/issue-free.md) |
| Refactoring | Behavior-preserving structural change with pinned contract, equivalence proof, and reader-load check | [playbooks/refactoring.md](playbooks/refactoring.md) |

## 2. Worker lifecycle via `handoff.py`

Use `/orchestration` for lifecycle and progress. Use subagents only for local read-only scouting or when Orca is unavailable. Implement clear, authorized work directly unless delegation is requested or needed. When working from an Issue read `../ship-issue/SKILL.md` before implementing yourself. Every change to `main` requires a PR. Use an independent Verifier for PRs and explicitly requested reviews.

For multi-owner or multi-round work, keep one compact private handoff per delivery across chats and Runs. Use private task notes or a private file outside the checkout. Pass its location to the next Coordinator. The active Coordinator alone updates these rows on assignment and return, including its own probes:

| Record | Key | Current facts |
|---|---|---|
| Work | repo + task or issue(s)/PR | authorized scope, acceptance criteria, current head, blocker, next action |
| Route | slice + responsibility + reviewer slot | agent, owning Run, worktree, current thread, last delta and delivery confirmation or pending recipient |
| Check | command/scenario + scope + inputs + revision + environment | one executor, assigned / running (job ID) / passed / failed, observed result and raw artifact pointer |

On takeover read the handoff and latest delta. Refresh Git state and reconcile pending work in the owning Run. Recover only missing facts. Check the actual verdict against the assignment and tested revision. Keep unresolved failures.

- **Dispatch**: `python3 <coordinate>/scripts/handoff.py dispatch --playbook issue-delivery --role <plan-issue|ship-issue|verify-pr> --target <ref> --base <branch> [--worktree <path>] [--evidence <facts|@file>] [--overrides <notes>] <role flags> --json (--start [--agent <id>] [--model <id>] [--effort <level>] | --send --to dispatch:<id> [--resume])`
- **Route by responsibility**: delegate read-only planning to `plan-issue --goal <request>` even before an Issue exists. For Issue delivery use `ship-issue [--deltas <changes>]` and `verify-pr [--run <clues>] [--audit <evidence>]`. Only planning may omit the checkout. Use `--playbook issue-free --goal <scope-and-checks>` with `--role owner|verifier` for a repository or revision, or `--role verify-pr --target "org/repo (PR #14)"` for a PR without an Issue.
- **Placement**: `--start` resolves the installed default agent and model on the local current workspace, using High where supported unless overridden. `--worktree` describes the checkout. For other placement pass `-- --worktree <selector>`. Omit unchanged optional fields only with `--resume`.
- **Reuse** the matching Route via `--send --to dispatch:<id>` or steer/resume the same subagent, even after closure. Both `--start` and `--send` include the full brief and role instructions by default. Add `--resume` only for same-task updates with unchanged role and instructions. For offline or subagent updates, render with `dispatch --resume`. Recover missing IDs via `worker-list` (scope to the owning `--run` when known). Respect Run ownership; route through the original coordinator when required. If `started_fresh`, restore missing context with a full brief.
- **Start** via `--start` for first assignments, required isolation, explicit fresh starts or confirmed unrecoverable threads. State why.
- **Before sending**, save any facts the next Coordinator cannot recover (unsaved local results, human decisions) and any subagent assignments. For parallel sends, first mark every intended recipient pending confirmation in one private handoff update, even if their roles are already listed.
- **Send once** per recipient (`--json` before `--`), concurrently for independent work. For a single recoverable Orca send, write only after dispatch. Record assignments, receipts, outcomes and IDs together once per send or batch. Advance only confirmed Routes. `accepted` confirms transport only. Reconcile interrupted or `unknown` sends against the original Run before retrying. Update immediately on non-dispatch turns.
- **Share facts** via `--evidence`: on continuation send only changes since that recipient’s last delivery and the next action. Cite raw artifacts by reference. Put each tested revision, result and path here once. Refer to the job in the action. Never forward the handoff, its path, peer opinions or verdicts.
- **Assign each gap once** before parallel dispatch. Before probing or delegating, credit matching results and follow pending jobs; keep explicit independent reproductions separate. Split mixed models by perspective under one Lead unless the playbook or human requires separate verdicts. Even then share checks, not judgments.
- Escalate blockers via `stop-the-line` on the active channel. Leave Orca teardown to `/orchestration`.

## 3. Batch related parallel work & guard merges

- **Triage Verifier findings before dispatch**: all Verifier receipts return to the Coordinator first (never forward raw receipts). Send accepted defects to the original Owner with cited evidence: contract and location for static findings, failing case and raw artifact for runtime failures. Return only the fix delta and fresh evidence or counterevidence to the original Verifier; never override an independent `FAIL` to `PASS`. Escalate unresolved contract decisions to the human; keep intermediate rounds off the PR timeline.
- **Batch related parallel work**: group related parallel issues or slices into one batch, integrate the Owners' branches into one combined PR (linking all included issues), and cover combined gates and cross-branch seams in one independent batch review.
- **Guard parallel merges**: for a moving base without CI or before allocating scarce hardware, use the target repository remote (`remote` from `start-task.sh` when available). Check `git merge-tree --write-tree <remote>/<base> <head>` and run offline gates on the integrated tree. Resolve conflicts with `git merge <remote>/<base>` and push normally.
- **Retarget stacked PRs before merge**: when a child PR targets a parent PR branch, retarget the child PR to the default base (or merge the parent without `--delete-branch` until retargeted) before deleting the parent branch.

## 4. Human decision relay

Relay a completed delivery or PR verdict as a tight, conversational brief in the human's language (no raw receipt fields or file lists):

- **Header**: verdict (`[VERDICT: PASS|PASS+NOTES|FAIL]`) and PR link when reviewed (or local delivery status when no PR/verdict exists yet), plus the exact decision needed.
- **Diagram (structural/flow changes only)**: one compact Mermaid diagram (`Before` vs `After` or flow, quoted labels) covering main boundary shifts; omit for trivial text-only or single-line fixes.
- **Decision topics (1–4)**: group by independent human decisions. Under each topic, write two crisp one-sentence bullets anchored to key modules, scripts, or artifacts:
  - **Idea**: why this approach and what changed (before → after).
  - **Verification**: plain-spoken scenario and outcome proving it works (no logs, byte/line counts, signatures, or routine test counts; link `show-me-change` or visuals if present).
- **Risks & gaps**: one short line for findings (`None.` if clean) and decision-relevant gaps. Validate with `python3 <coordinate>/scripts/handoff.py check-relay [--local] <file>` (`--local` when no verdict exists yet) before relaying.

Kickoff-injected worker contract and playbook router pattern adapted from `pstack/skills/poteto-mode/SKILL.md`, `pstack/skills/poteto-mode/worker.md`, and `pstack/skills/poteto-mode/playbooks/refactoring.md` in [cursor/plugins](https://github.com/cursor/plugins) (MIT License, Copyright (c) 2026 Lauren Tan).
