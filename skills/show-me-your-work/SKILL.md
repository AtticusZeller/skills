---
name: show-me-your-work
description: "Maintain an append-only TSV decision trail for long-running, multi-phase, or unattended work, audit it against the active run transcript across Claude Code, Codex, Pi, and Antigravity, and run a cross-model Attention review for handoffs and PR workflows. Use manually via /show-me-your-work."
disable-model-invocation: true
---

# Show Me Your Work

Keep one canonical, append-only decision trail so a human reviewer can audit judgment and evidence rather than reading every diff line blind.

## Log format and recording

Store one decision per row in a 6-column TSV (`references/decisions-header.tsv` holds the canonical header). Every cell stays on one line; `evidence` holds concrete, resolving pointers rather than prose.

- `ts`: UTC ISO-8601 (`YYYY-MM-DDTHH:MM:SSZ`).
- `phase`: workstream, milestone, or `start` (reserved exclusively for run boundaries).
- `decision`: concrete choice or action taken.
- `why`: plain-language reason; avoid buzzwords or vague labels.
- `evidence`: resolving pointers (commit SHAs, command outputs, `file:line`, artifact paths, PR links).
- `result`: concrete outcome or gate state (`tests green`, `reverted`, `0 lint errors`, `blocked`, `open`).

```tsv
ts	phase	decision	why	evidence	result
2026-06-01T09:10:00Z	scope	split auth refactor from cache changes	keep migration diff small and reversible	commit 4d8e21a	2-stage plan ready
2026-06-01T10:30:00Z	auth	reverted cookie rewrite, patched delimiter check	full rewrite broke legacy signed tokens	git reset --hard 4d8e21a, tests/test_auth.py:142	reverted, 19/19 pass
```

Append rows with `scripts/log.sh <logfile> <phase> <decision> <why> <evidence> <result>` (see `scripts/log.sh --help` for header creation, UTC timestamping, and TSV/formula sanitization).

Log decisions and checkpoints, not every shell command: design forks and rejected alternatives; completed work with verification; pivots, rollbacks, or discarded subagent output with trigger; blockers surfaced or failing gates fixed; one row per iteration in loops. Keep history strictly append-only — never edit or delete prior rows; supersede a bad call or inaccurate claim with a new row and resolving evidence. Prefer evidence from committed tests or scripts over one-off manual checks.

## Multi-run handoff (`start` rows)

A run is one agent conversation across its turns; a handoff, replacement agent, or fresh session starts a new run. Before appending in a resumed turn, inspect the log tail to check whether another run wrote after you. Whenever a run writes to a non-empty log — or writes again after another run's `start` row — its first new row must use phase `start`, stating earlier runs' `ts` range in `decision` or `why` and identifying the current run (session, conversation, or agent ID) in `evidence`.

## Storage and PR delivery

Keep the log local and untracked by default — `$(git rev-parse --absolute-git-dir)/decisions.tsv` inside any git repo (keeps `git status` clean across checkouts and worktrees), `decisions.tsv` in a non-git directory, or `.audit/<slug>.tsv` for parallel streams — and commit it only when explicitly asked. Render locally with `column -s$'\t' -t decisions.tsv` (committed TSVs render as tables on GitHub).

In PR workflows, reference `show-me-your-work` instead of redefining log columns, leave the raw TSV local, and include two items in the PR description: a short summary of key decisions with evidence pointers, and the `## Attention` section below.

## Transcript self-audit

Before handing back, audit only this run's stretches (from log creation or each of this run's `start` rows up to the next run's `start` row) against the active run's transcript:

- Claude Code: `~/.claude/projects/<encoded-cwd>/<session-id>.jsonl`
- Codex: `~/.codex/sessions/<yyyy>/<mm>/<dd>/*.jsonl`
- Pi: `~/.pi/agent/sessions/<encoded-cwd>/*.jsonl`
- Antigravity: `~/.gemini/antigravity-cli/brain/<conversation-id>/.system_generated/logs/transcript.jsonl` (read specific lines of sibling `transcript_full.jsonl` when `truncated_fields` hides audited output)

Privacy rule: inspect ONLY the current run's transcript file; never glob across unrelated sessions, projects, or private conversations.

Confirm every row in this run's stretches maps to a real decision or action in the transcript and every evidence pointer resolves and backs the claim. Append any omitted material fork, pivot, revert, or abandoned attempt. Never rewrite or remove prior rows (even mistaken ones); append a superseding row with the real event and valid evidence, including when this run disproves an earlier run's row.

## Cross-model review and `Attention`

Before handing back or opening a PR, spawn a read-only reviewer on a **different vendor's model family** than the implementer (for example, OpenAI reviewing Anthropic, or Google reviewing OpenAI). Never self-review on the same model family.

Give the reviewer the decision log and active run's transcript for a targeted risk scan (not a redo of the work): weak, stale, or absent evidence; skipped or unproven verification; risky choices in hindsight (premature scope, hidden assumptions, papering over a symptom); and material gaps a human would miss on a skim.

End handoffs and PR descriptions with `## Attention`, putting `reviewed by <model>` (the reviewer's concrete model identifier) on its own first line and `No flags` when nothing warrants escalation. If no different-vendor model is available in the runtime, write `reviewed by none (cross-model reviewer unavailable: <reason>)` instead of self-reviewing or omitting the line:

```markdown
## Attention
reviewed by <model>

- <row ts or phase>: <concrete risk, weak evidence, or gap>
```

---

Adapted from pstack/skills/show-me-your-work in [cursor/plugins](https://github.com/cursor/plugins) (MIT License, Copyright (c) 2026 Lauren Tan).
