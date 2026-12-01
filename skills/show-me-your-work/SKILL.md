---
name: show-me-your-work
description: "Maintain an append-only TSV decision trail for long-running, multi-phase, or unattended work, audit it against the active run transcript across Claude Code, Codex, Pi, and Antigravity, and run a cross-model Attention review for handoffs and pull requests. Use manually via /show-me-your-work or when delivering audited work with ship-issue or verify-pr."
disable-model-invocation: true
---

# Show Me Your Work

Keep one canonical, append-only decision trail so a human reviewer can audit judgment and evidence rather than reading every diff line blind.

## Log format

Store one decision per row in a 6-column TSV file (`references/decisions-header.tsv` holds the canonical header). Every cell stays on one line, and `evidence` holds concrete pointers rather than prose paragraphs.

- `ts`: UTC ISO-8601 timestamp (`YYYY-MM-DDTHH:MM:SSZ`).
- `phase`: workstream, milestone, or `start` for run boundaries.
- `decision`: concrete choice or action taken.
- `why`: plain-language reason behind the call; avoid buzzwords or vague labels.
- `evidence`: resolving pointers that prove the claim (commit SHAs, command outputs, `file:line`, artifact paths, PR links).
- `result`: concrete outcome or gate state (`tests green`, `reverted`, `0 lint errors`, `blocked`, `open`).

Example:

```tsv
ts	phase	decision	why	evidence	result
2026-06-01T09:10:00Z	scope	split auth refactor ahead of session cache changes	keep migration diff small and reversible	commit 4d8e21a	2-stage plan ready
2026-06-01T09:45:00Z	auth	captured baseline token validation tests before edits	prove existing expiry behavior stays intact	uv run pytest tests/test_auth.py	18 passed
2026-06-01T10:30:00Z	auth	reverted cookie parser rewrite and patched delimiter check	full rewrite broke legacy signed tokens in regression suite	git reset --hard 4d8e21a, tests/test_auth.py:142	reverted, minimal fix passes 19/19
```

## Recording rows

Use `scripts/log.sh <logfile> <phase> <decision> <why> <evidence> <result>` to append rows. The script creates missing parent directories, writes the canonical header when the file is absent or empty, stamps UTC `ts`, replaces tabs and CR/LF bytes with single spaces, and prefixes cells starting with `=`, `+`, `-`, or `@` with `'` to neutralize spreadsheet formula injection.

Log decisions and checkpoints, not every shell command:
- A design fork chosen and the rejected alternative.
- A completed unit of work paired with its verification result.
- A pivot, rollback, or discarded subagent output with its trigger.
- A blocker surfaced or a failing gate fixed.
- For iterative loops, one row per iteration.

Keep history strictly append-only. Never edit or delete prior rows; supersede a bad call or inaccurate claim with a new row that states the correction and points to resolving evidence. Prefer evidence produced by committed tests or scripts over one-off manual checks.

## Multi-run handoff (`start` rows)

A run is one agent conversation across its turns. A handoff, replacement agent, or fresh session starts a new run.

Before appending in a resumed turn, inspect the tail of the log to see whether another run wrote after you. Whenever a run writes to a log that already contains rows — or writes again after another run's `start` row — its first new row must use phase `start`:
- In `decision` or `why`, state the `ts` range of prior rows written by earlier runs.
- In `evidence`, identify the current run (session ID, conversation ID, or agent ID).
- Reserve phase `start` exclusively for run boundaries.

## Storage and PR delivery

Keep the log as a local working artifact by default — `decisions.tsv` in the work directory, `$(git rev-parse --git-dir)/decisions.tsv` inside a git worktree, or `.audit/<slug>.tsv` when running parallel streams — and keep it out of git. Commit the TSV only when explicitly requested.

When shipping a pull request (including `ship-issue` or `verify-pr` workflows), leave the raw TSV local and include two things in the PR description: a short summary of key decisions with their evidence pointers, and the cross-model `Attention` section below.

## Transcript self-audit

Before handing back, verify the log against what actually happened in this run's transcript. Check only this run's stretches (from log creation or each of this run's `start` rows up to the next run's `start` row).

Locate the active run's transcript for your harness:
- Claude Code: `~/.claude/projects/<encoded-cwd>/<session-id>.jsonl`
- Codex: `~/.codex/sessions/<yyyy>/<mm>/<dd>/*.jsonl`
- Pi: `~/.pi/agent/sessions/<encoded-cwd>/*.jsonl`
- Antigravity: `~/.gemini/antigravity-cli/brain/<conversation-id>/.system_generated/logs/transcript.jsonl`

Privacy rule: inspect ONLY the current run's transcript file. Never glob across unrelated sessions, projects, or private conversations.

During the audit:
- Confirm every row in this run's stretches maps to a real decision or action in the transcript.
- Confirm every evidence pointer resolves and backs the stated claim.
- Append any material fork, pivot, revert, or abandoned attempt that shaped the result but was omitted.
- Never rewrite or remove prior rows, even fabricated or mistaken ones; append a superseding row with the real event and valid evidence. If this run's work proves an earlier run's row wrong, supersede it the same way.

## Cross-model review and `Attention`

Before handing back or publishing a PR, spawn a read-only reviewer on a **different vendor's model family** than the implementer (for example, OpenAI reviewing Anthropic, or Google reviewing OpenAI). Never self-review on the same model family.

Give the reviewer the decision log and the current run's transcript. Ask for a targeted risk scan (not a redo of the work) covering:
- Decisions backed by weak, stale, or absent evidence.
- Verification steps skipped or claimed without matching proof in the transcript.
- Choices that look risky in hindsight (premature scope, hidden assumptions, papering over a symptom).
- Material gaps a human would miss on a quick skim.

End the handoff message — and include in the PR description — an `Attention` section formatted as:

```markdown
## Attention
reviewed by <model>

- <row ts or phase>: <concrete risk, weak evidence, or gap>
```

Put `reviewed by <model>` on its own first line using the reviewer's concrete model identifier. Use `No flags` when the reviewer finds nothing worth escalating; never omit the model line.

## Inspecting and composing

Render a local trail in the terminal with `column -s$'\t' -t decisions.tsv`; committed TSVs render as tables on GitHub. Other workflows (such as `ship-issue` or `verify-pr`) should reference `show-me-your-work` instead of redefining log columns.

---

Adapted from pstack/skills/show-me-your-work in [cursor/plugins](https://github.com/cursor/plugins) (MIT License, Copyright (c) 2026 Lauren Tan).
