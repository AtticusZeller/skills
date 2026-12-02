# Tier 2: Blind A/B Compare

Use Tier 2 only for major rewrites where regression against the baseline skill is uncertain.
Default to Tier 1 otherwise.

## Blinding non-negotiables

- **Zero leak words.** Never put `eval`, `test`, `judge`, `rubric`, `score`, `compare`,
  `benchmark`, `candidate`, or `arena` in the workspace path, directory slug, git branch,
  commit message, or prompt. Pass `--blind` and `--prompt-file` to `scripts/prepare-eval.sh`
  so violations abort with exit 2 before launch.
- **No chain-eliciting cues.** Write the prompt as a natural user request. Do not hint at
  checklist steps, internal skill sections, or output formats unless a real user would ask.
- **Sanitized parallel directories.** Create two neutral sibling workspaces (such as
  `--slug arm-a` and `--slug arm-b`) with identical seed fixtures (`--copy-from`,
  `--git-init`). Mount baseline in one arm and revised in the other; keep the mapping out of
  both workspaces.
- **Fresh identical workers.** Run both arms in fresh sessions on the same model and harness
  with zero shared context from the parent session.

## Audit and cross-model judging

1. **Transcript audit first.** Run `scripts/inspect-transcript.py --transcript <path> --skill <name>`
   on both arms before judging outputs. Disqualify or rerun an arm that never loaded
   `SKILL.md` when expected or failed due to sandbox infrastructure.
2. **Sanitize artifacts.** Copy each arm's diff, created files, and final output into an
   anonymized bundle labeled only `Arm A` and `Arm B`, stripping paths, timestamps, and
   skill metadata.
3. **Cross-model blind judge.** Send the user prompt and both anonymized bundles to a
   different model family than the workers. Require concrete wins, regressions, and a winner
   grounded in artifacts.
4. **Unblind last.** Reveal baseline vs revised only after the verdict is written, then
   report verified wins, regressions, and remaining gaps in PR Verification.
