---
name: eval
description: Evaluate a new or substantially changed agent skill in an isolated live sandbox before merging. Prepares a clean workspace outside the repo mounting only the candidate skill, runs a fresh isolated agent on an organic user prompt, audits the raw execution transcript rather than self-reports, and inspects real artifacts. Use when verifying a candidate skill or running an optional blind A/B comparison against a baseline.
disable-model-invocation: true
---

# Eval

Verify that a skill changes real agent behavior in a fresh workspace — never rely on static lint alone or an agent's self-report.

## Tier 1: Single-run live sandbox eval (default gate)

Run Tier 1 for every new or substantially changed skill before merging.

1. **Prepare an isolated sandbox outside the repo** (`scripts/prepare-eval.sh --help` lists all flags):

   ```bash
   bash scripts/prepare-eval.sh --slug <task-slug> --skill <path/to/skills/candidate> [--copy-from <fixture-dir>] [--git-init]
   ```

   This creates `/tmp/skill-eval-<slug>-XXXXXX` (or `--out-dir`), mounts `.agents/skills/<name>`, and symlinks `.claude/skills/<name>`.

2. **Write an organic user prompt.** Frame a realistic task without mentioning evaluation, rubrics, grading, or internal mechanics. Only invoke `/<name>` or `$<name>` when the candidate skill is manual-only.

3. **Run a fresh isolated worker.** Launch a fresh agent or subagent rooted in the sandbox with zero parent history. Never run the eval inside the authoring session or against the live skills checkout.

4. **Audit the actual transcript** (`scripts/inspect-transcript.py --help` covers Antigravity, Claude Code, Codex, and Pi):

   ```bash
   scripts/inspect-transcript.py --transcript <path/to/transcript.jsonl> --skill <name>
   ```

   Confirm `skill_read (<name>): yes`, verify which references and scripts ran, and inspect every tool error.

5. **Inspect real artifacts.** Verify created or modified files, `git diff`, and real command outputs against task criteria.

6. **Prune and report for PR Verification.** Remove or tighten rules the worker ignored or worked around. Report in the PR Verification section:
   - **Verified behaviors**: concrete actions and invariants proven by transcript and artifacts (not bare command names and `exit 0`).
   - **Dead or redundant rules pruned**: instructions removed or rewritten after live execution.
   - **Unverified gaps**: behaviors not exercised by this run.

## Tier 2: Optional blind A/B compare

Use only for major rewrites where regression against the baseline is uncertain. Read [references/ab-blind.md](references/ab-blind.md) first and pass `--blind` to `scripts/prepare-eval.sh` so leak words fail before launch.

Tier 2 blind-eval protocol adapted from pstack/skills/poteto-mode/playbooks/eval.md in [cursor/plugins](https://github.com/cursor/plugins) (MIT License, Copyright (c) 2026 Lauren Tan).
