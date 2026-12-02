---
name: eval-skill
description: Evaluate a new or substantially changed agent skill in an isolated live sandbox before merging. Prepares a clean workspace outside the repo mounting only the candidate skill, runs a fresh isolated agent on an organic user prompt, audits the raw execution transcript rather than self-reports, and inspects real artifacts. Use when verifying a candidate skill or running an optional blind A/B comparison against a baseline.
disable-model-invocation: true
---

# Eval Skill

Verify that a skill changes real agent behavior in a fresh workspace — never rely on static lint alone or an agent's self-report.

## Tier 1: Single-run live sandbox eval (default gate)

Run Tier 1 for every new or substantially changed skill before merging.

1. **Prepare an isolated sandbox outside the repo.** Mount only the candidate skill (plus any seed fixture via `--copy-from` and `--git-init` if the skill operates on a git repo):

   ```bash
   bash scripts/prepare-eval.sh \
     --slug <task-slug> \
     --skill <path/to/skills/candidate> \
     [--copy-from <fixture-dir>] [--git-init]
   ```

   `prepare-eval.sh` creates `/tmp/skill-eval-<slug>-XXXXXX` (or `--out-dir` outside the repo), mounts into `.agents/skills/<name>`, and symlinks `.claude/skills/<name>`.

2. **Write an organic user prompt.** Frame a realistic task a user would ask without mentioning evaluation, rubrics, grading, or internal skill mechanics. Do not coach the worker to read the skill unless the skill is manual-only (where invoking `/<name>` or `$<name>` is the realistic entry point).

3. **Run a fresh isolated worker.** Launch a fresh agent or subagent rooted in the sandbox workspace with zero parent conversation history. Never run the eval inside the authoring session or against the live skills checkout.

4. **Audit the actual transcript.** Never trust the worker's summary of what it read or executed. Run `inspect-transcript.py` on the worker's raw transcript file (Antigravity, Claude Code, Codex, or Pi):

   ```bash
   scripts/inspect-transcript.py --transcript <path/to/transcript.jsonl> --skill <name>
   ```

   Confirm `skill_read (<name>): yes`, verify which reference files and scripts actually ran, and inspect every reported tool error.

5. **Inspect real artifacts.** Check files created or modified in the sandbox, `git diff`, and actual command outputs and exit codes against the task's acceptance criteria.

6. **Prune and report for PR Verification.** Remove or tighten any skill rule the worker ignored, misunderstood, or worked around. In the PR Verification section, report:
   - **Verified behaviors**: concrete actions and invariants proven by the transcript and artifacts (never bare command names and `exit 0`).
   - **Dead or redundant rules pruned**: instructions removed or rewritten after seeing live execution.
   - **Unverified gaps**: behaviors not exercised by this run (hardware, credentials, or untested branches).

## Tier 2: Optional blind A/B compare

Run Tier 2 only for major rewrites where regression against the baseline skill is uncertain. Read [references/ab-blind.md](references/ab-blind.md) before preparing workspaces, and pass `--blind` to `scripts/prepare-eval.sh` so leak words fail before launch.

## Resources

- `scripts/prepare-eval.sh`: creates an isolated sandbox outside the repo, mounts candidate skills into `.agents/skills/` and `.claude/skills/`, and enforces `--blind` leak-word checks.
- `scripts/inspect-transcript.py`: parses Antigravity, Claude Code, Codex, and Pi JSONL transcripts and reports harness, turns, deduplicated files read, commands run, `SKILL.md` read proof, and tool errors.
- `references/ab-blind.md`: blinding rules and cross-model judging protocol for Tier 2 comparisons.

Tier 2 blind-eval protocol adapted from pstack/skills/poteto-mode/playbooks/eval.md in [cursor/plugins](https://github.com/cursor/plugins) (MIT License, Copyright (c) 2026 Lauren Tan).
