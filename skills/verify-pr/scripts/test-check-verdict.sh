#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
script="$script_dir/check-verdict.sh"
template="$script_dir/../assets/verdict.template.md"
tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT

fail() {
  printf '[FAIL] %s\n' "$*" >&2
  exit 1
}

sha1="1111111111111111111111111111111111111111"
sha2="2222222222222222222222222222222222222222"
pid1="aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"

expect_pass() {
  local label="$1" file="$2"
  if ! bash "$script" "$file" >"$tmp_dir/out" 2>"$tmp_dir/err"; then
    fail "$label: expected pass, got failure:\n$(cat "$tmp_dir/err")"
  fi
}

expect_fail() {
  local label="$1" file="$2" expected_pattern="$3"
  local rc=0
  bash "$script" "$file" >"$tmp_dir/out" 2>"$tmp_dir/err" || rc=$?
  [[ "$rc" == 1 ]] || fail "$label: expected exit 1, got $rc (stderr: $(cat "$tmp_dir/err"))"
  grep -Eq -- "$expected_pattern" "$tmp_dir/err" ||
    fail "$label: expected stderr matching /$expected_pattern/, got:\n$(cat "$tmp_dir/err")"
}

bash "$script" --help >"$tmp_dir/help" 2>"$tmp_dir/err" ||
  fail "--help failed: $(cat "$tmp_dir/err")"
grep -q -- "Exit codes:" "$tmp_dir/help" || fail "--help missing Exit codes"

rc=0
bash "$script" >/dev/null 2>"$tmp_dir/err" || rc=$?
[[ "$rc" == 2 ]] || fail "missing arg expected exit 2, got $rc"

rc=0
bash "$script" "$tmp_dir/nonexistent.md" >/dev/null 2>"$tmp_dir/err" || rc=$?
[[ "$rc" == 2 ]] || fail "missing file expected exit 2, got $rc"

expect_fail "unfilled template" "$template" "placeholder"

cat >"$tmp_dir/valid-pass.md" <<EOF
[VERDICT: PASS]
- head_sha: \`$sha1\`
- patch_id: \`$pid1\`

### Summary (L1–L5)

- **L1:** Changes stay inside the owning module and preserve existing CLI contracts.
- **L2:** All unit, lint, and regression checks pass on the PR head.
- **L3:** Independent multi-seed runtime verification passed with clean teardown.
- **L4:** Diff matches every confirmed task and documentation rules remain satisfied.
- **L5:** Inspect the attached visual renders and decide whether to merge.

### Runtime L3 Evidence

- Execution: independent
- Coverage: 3 representative tasks across 3 seeds each with randomized initial states.
- Metrics: 9/9 passed, mean latency 42ms, 0 NaN values, 0 leaked processes.
- Visuals: ![Depth and mask overlay](./l3-overlay.png)

### Findings / Follow-ups

- \`None.\`

### Remaining Human L5 Acceptance

- Review the rendered overlay image above and confirm merge readiness.

<details>
<summary>Coordinator Audit Details</summary>

#### Commands & Exit Codes

- (L1) \`git diff --name-only origin/main...HEAD && git diff --check origin/main...HEAD\` — exit \`0\`: scoped to owning files only
- (L2) \`uv run pytest -v tests/test_core.py\` — exit \`0\`: 42 passed
- (L3) \`./scripts/run_eval.sh --seeds 3 --randomize\` — exit \`0\`: 9/9 passed

#### Code Audit & Evidence Notes

- \`src/core.py:42\` — verified edge-case handling for empty payloads and generic \`Vec<f32>\` serialization.

\`\`\`text
Traceback snippet example: <module> handled cleanly with p < 0.05 and latency < 10ms
\`\`\`

</details>
EOF
expect_pass "valid PASS independent with visual" "$tmp_dir/valid-pass.md"

cat "$tmp_dir/valid-pass.md" | bash "$script" - >/dev/null 2>"$tmp_dir/err" ||
  fail "stdin '-' mode failed: $(cat "$tmp_dir/err")"

cat >"$tmp_dir/valid-pass-na-visual.md" <<EOF
[VERDICT: PASS+NOTES]
- head_sha: \`$sha1\`
- patch_id: \`$pid1\`

### Summary (L1-L5)

- **L1:** Module boundaries and backward compatibility are intact.
- **L2:** Automated test suite and linter pass without errors.
- **L3:** Independent CLI invocation verified happy paths and invalid-input errors.
- **L4:** Diff matches the confirmed issue; one non-blocking cleanup filed.
- **L5:** Confirm release readiness after reading the summary.

### Runtime L3 Evidence

- Execution: independent
- Coverage: Valid payloads, malformed JSON, empty files, and repeated runs.
- Metrics: 6/6 scenarios matched expected exit codes; 0 temp files leaked.
- Visuals: N/A — pure CLI text output with no visual artifact.

### Findings / Follow-ups

- Non-blocking (\`PASS+NOTES\`): \`src/cli.py:18\` — consider supporting colorized output (follow-up: \`#99\`)

### Remaining Human L5 Acceptance

- After merge, run \`bash scripts/install-skills.sh\` to sync local copies.

<details>
<summary>Coordinator Audit Details</summary>

#### Commands & Exit Codes

- (L2) \`bash scripts/validate.sh\` — exit \`0\`: all checks passed
- (L3) \`./bin/tool --check sample.json\` — exit \`0\`: validated 6 fixtures

</details>
EOF
expect_pass "valid PASS+NOTES independent with Visuals N/A reason" "$tmp_dir/valid-pass-na-visual.md"

cat >"$tmp_dir/valid-rebase.md" <<EOF
[VERDICT: PASS]
- head_sha: \`$sha2\`
- patch_id: \`$pid1\`
- rebase_of: \`$sha1\`

### Summary (L1–L5)

- **L1:** Patch identity matches the previously verified commit exactly.
- **L2:** CI checks are green on the rebased head commit.
- **L3:** Runtime verification carried forward from the prior verified head via identical patch-id.
- **L4:** Rebase introduced no diff changes outside the prior verified scope.
- **L5:** Ready for human merge decision.

### Runtime L3 Evidence

- Execution: rebase-carry-forward
- Coverage: Carried forward from \`$sha1\` with identical stable patch-id.
- Metrics: Prior independent run metrics unchanged (9/9 passed).
- Visuals: Carried forward from prior verdict comment on \`$sha1\`.

### Findings / Follow-ups

- \`None.\`

### Remaining Human L5 Acceptance

- None.

<details>
<summary>Coordinator Audit Details</summary>

#### Commands & Exit Codes

- (L1) \`bash patch-id.sh --compare $pid1\` — exit \`0\`: exact patch-id match

</details>
EOF
expect_pass "valid PASS rebase-carry-forward with rebase_of" "$tmp_dir/valid-rebase.md"

cat >"$tmp_dir/valid-not-applicable.md" <<EOF
[VERDICT: PASS]
- head_sha: \`$sha1\`
- patch_id: \`$pid1\`

### Summary (L1–L5)

- **L1:** Documentation allowlist and heading structure checks pass.
- **L2:** Markdown linter and repository validation pass.
- **L3:** Not applicable because the change only updates static Markdown documentation.
- **L4:** Claims match the current code and git history.
- **L5:** Confirm prose clarity before merge.

### Runtime L3 Evidence

- Execution: not-applicable (docs-only Markdown change with no executable runtime path)
- Coverage: N/A — no runtime code modified.
- Metrics: N/A — no runtime code modified.
- Visuals: N/A — static documentation diff only.

### Findings / Follow-ups

- \`None.\`

### Remaining Human L5 Acceptance

- Confirm documentation wording before merge.

<details>
<summary>Coordinator Audit Details</summary>

#### Commands & Exit Codes

- (L2) \`bash scripts/check-docs.sh\` — exit \`0\`: allowlist and length clean

</details>
EOF
expect_pass "valid PASS not-applicable with reason" "$tmp_dir/valid-not-applicable.md"

cat >"$tmp_dir/valid-fail-blocked.md" <<EOF
[VERDICT: FAIL]
- head_sha: \`$sha1\`
- patch_id: \`$pid1\`

### Summary (L1–L5)

- **L1:** Module boundaries and static schema checks pass.
- **L2:** Unit tests and linter pass on the PR head.
- **L3:** Blocked because no GPU worker was free to execute required live verification.
- **L4:** Code audit found no static defects, but required runtime evidence is unverified.
- **L5:** Not ready for merge until independent L3 verification completes.

### Runtime L3 Evidence

- Execution: blocked (GPU host unavailable during verification window)
- Coverage: Not executed.
- Metrics: Not collected.
- Visuals: N/A — runtime verification blocked before rendering.

### Findings / Follow-ups

- Blocking (\`FAIL\` only): \`src/runner.py:1\` — required independent L3 verification could not execute due to unavailable GPU host.

### Remaining Human L5 Acceptance

- Re-run verification once GPU capacity is available.

<details>
<summary>Coordinator Audit Details</summary>

#### Commands & Exit Codes

- (L2) \`uv run pytest -v\` — exit \`0\`: 24 passed
- (L3) \`ssh gpu-box nvidia-smi\` — exit \`1\`: all slots occupied

</details>
EOF
expect_pass "valid FAIL with Execution blocked" "$tmp_dir/valid-fail-blocked.md"

cat >"$tmp_dir/bad-missing-details.md" <<EOF
[VERDICT: PASS]
- head_sha: \`$sha1\`
- patch_id: \`$pid1\`

### Summary (L1–L5)

- **L1:** OK.
- **L2:** OK.
- **L3:** OK.
- **L4:** OK.
- **L5:** None.

### Runtime L3 Evidence

- Execution: independent
- Coverage: 3 scenarios across 2 seeds.
- Metrics: 6/6 passed.
- Visuals: N/A — pure CLI tool.

### Findings / Follow-ups

- \`None.\`

### Remaining Human L5 Acceptance

- None.
EOF
expect_fail "missing details block" "$tmp_dir/bad-missing-details.md" "missing collapsible '<details>"

cat >"$tmp_dir/bad-unclosed-details.md" <<EOF
$(cat "$tmp_dir/bad-missing-details.md")

<details>
<summary>Coordinator Audit Details</summary>

- (L2) \`pytest\` — exit \`0\`
EOF
expect_fail "unclosed details block" "$tmp_dir/bad-unclosed-details.md" "unclosed '<details>'"

sed '/^### Runtime L3 Evidence$/i\
```bash\
uv run pytest -v\
```\
' "$tmp_dir/valid-pass.md" >"$tmp_dir/bad-top-fence.md"
expect_fail "fenced code block in top fold" "$tmp_dir/bad-top-fence.md" "fenced code blocks are forbidden outside <details>"

sed 's/- \*\*L2:\*\* .*/- **L2:** `uv run ruff check src\/ \&\& uv run pytest -v` passed all tests./' \
  "$tmp_dir/valid-pass.md" >"$tmp_dir/bad-top-chain.md"
expect_fail "chained command in top fold" "$tmp_dir/bad-top-chain.md" "chained shell commands|chained command"

sed 's/- \*\*L2:\*\* .*/- **L2:** `bash scripts\/check-all.sh` passed cleanly./' \
  "$tmp_dir/valid-pass.md" >"$tmp_dir/bad-top-cli.md"
expect_fail "raw CLI command in top-fold summary" "$tmp_dir/bad-top-cli.md" "raw CLI command"

sed 's/9\/9 passed/<pass-rate>/' "$tmp_dir/valid-pass.md" >"$tmp_dir/bad-placeholder.md"
expect_fail "unreplaced placeholder" "$tmp_dir/bad-placeholder.md" "unreplaced template placeholder"

sed 's/- Execution: independent/- Execution: blocked (GPU occupied)/' \
  "$tmp_dir/valid-pass.md" >"$tmp_dir/bad-pass-blocked.md"
expect_fail "PASS with Execution blocked" "$tmp_dir/bad-pass-blocked.md" "cannot issue '\[VERDICT: PASS\]' when L3 Execution is 'blocked'"

sed 's/^\[VERDICT: PASS\]$/[VERDICT: PASS+NOTES]/; s/- Execution: independent/- Execution: blocked (stub weights only)/' \
  "$tmp_dir/valid-pass.md" >"$tmp_dir/bad-pass-notes-blocked.md"
expect_fail "PASS+NOTES with Execution blocked" "$tmp_dir/bad-pass-notes-blocked.md" "cannot issue '\[VERDICT: PASS\+NOTES\]' when L3 Execution is 'blocked'"

sed '/^- rebase_of:/d' "$tmp_dir/valid-rebase.md" >"$tmp_dir/bad-rebase-no-header.md"
expect_fail "rebase-carry-forward without rebase_of" "$tmp_dir/bad-rebase-no-header.md" "requires a valid '- rebase_of:"

sed 's/- Execution: not-applicable (.*)/- Execution: not-applicable/' \
  "$tmp_dir/valid-not-applicable.md" >"$tmp_dir/bad-na-no-reason.md"
expect_fail "not-applicable without reason" "$tmp_dir/bad-na-no-reason.md" "'not-applicable' requires a non-empty reason"

sed 's/- Execution: independent/- Execution: skipped (reviewed PR logs)/' \
  "$tmp_dir/valid-pass.md" >"$tmp_dir/bad-skipped-mode.md"
expect_fail "invalid Execution skipped" "$tmp_dir/bad-skipped-mode.md" "invalid Execution value"

sed '/^- Coverage:/d' "$tmp_dir/valid-pass.md" >"$tmp_dir/bad-missing-coverage.md"
expect_fail "independent missing Coverage" "$tmp_dir/bad-missing-coverage.md" "requires non-empty '- Coverage:'"

sed '/^- Metrics:/d' "$tmp_dir/valid-pass.md" >"$tmp_dir/bad-missing-metrics.md"
expect_fail "independent missing Metrics" "$tmp_dir/bad-missing-metrics.md" "requires non-empty '- Metrics:'"

sed '/^- Visuals:/d' "$tmp_dir/valid-pass.md" >"$tmp_dir/bad-missing-visuals.md"
expect_fail "independent missing Visuals" "$tmp_dir/bad-missing-visuals.md" "requires non-empty '- Visuals:'"

sed 's/- Visuals: .*/- Visuals: N\/A/' "$tmp_dir/valid-pass.md" >"$tmp_dir/bad-visuals-bare-na.md"
expect_fail "independent Visuals bare N/A" "$tmp_dir/bad-visuals-bare-na.md" "'- Visuals: N/A' must include a concrete reason"

cat >"$tmp_dir/repro-flat-command-wall-and-skipped-l3.md" <<EOF
[VERDICT: PASS]
- head_sha: \`$sha1\`
- patch_id: \`$pid1\`

### Checks Run

- (L1) \`git diff --name-only origin/exp...HEAD && git diff --check origin/exp...HEAD\` & \`python3 -I -X importtime scripts/serve_sim.py --help\` — pass.
- (L2) \`uv run --no-project --with ruff ruff check src/service.py tests/test_service.py\` — pass; 63 passed.
- (L3) Live GPU re-run skipped because GPU slot is occupied; audited PR pasted L3 logs.
- (L4) Code audit — pass.

### Findings / Follow-ups

- \`None.\`

### Remaining Human L5 Acceptance

- Review PR diff and pasted L3 logs before merge.
EOF
rc=0
bash "$script" "$tmp_dir/repro-flat-command-wall-and-skipped-l3.md" >"$tmp_dir/out" 2>"$tmp_dir/err" || rc=$?
[[ "$rc" == 1 ]] || fail "historical flat+skipped repro expected exit 1, got $rc"
grep -q "missing collapsible '<details>" "$tmp_dir/err" || fail "historical repro missing layout error"
grep -q "chained shell commands" "$tmp_dir/err" || fail "historical repro missing top-fold command-chain error"
grep -q "missing required top-fold section '### Runtime L3 Evidence'" "$tmp_dir/err" || fail "historical repro missing Runtime L3 Evidence error"

cat >"$tmp_dir/repro-skipped-remote-rerun.md" <<EOF
[VERDICT: PASS]
- head_sha: \`$sha1\`
- patch_id: \`$pid1\`

### Summary (L1–L5)

- **L1:** Contract and boundary checks pass.
- **L2:** Automated unit and lint suite passes.
- **L3:** Audited author logs instead of running remote verification.
- **L4:** Diff audit matches the confirmed issue.
- **L5:** Sign off on live execution before merge.

### Runtime L3 Evidence

- Execution: blocked (skipped remote re-run per offline review scope)
- Coverage: Author reported 3 seeds.
- Metrics: Author reported 3/3 passed.
- Visuals: N/A — offline audit only.

### Findings / Follow-ups

- \`None.\`

### Remaining Human L5 Acceptance

- Sign off on live run before merge.

<details>
<summary>Coordinator Audit Details</summary>

#### Commands & Exit Codes

- (L2) \`bash scripts/check-all.sh\` — exit \`0\`: 88 passed

</details>
EOF
expect_fail "historical skipped remote re-run PASS" "$tmp_dir/repro-skipped-remote-rerun.md" "cannot issue '\[VERDICT: PASS\]' when L3 Execution is 'blocked'"

sed 's/- Execution: blocked (.*)/- Execution: independent/; s/- Coverage: .*/- Coverage: 3 tasks across 3 seeds with randomized initial poses./; s/- Metrics: .*/- Metrics: 9\/9 passed, 0 planner errors, clean post-run teardown./; s/- Visuals: .*/- Visuals: ![Rollout contact sheet](.\/rollout.png)/' \
  "$tmp_dir/repro-skipped-remote-rerun.md" >"$tmp_dir/repro-fixed-independent.md"
expect_pass "rewritten historical repro passes with independent L3" "$tmp_dir/repro-fixed-independent.md"

sed 's/^\[VERDICT: PASS\]$/[VERDICT: MAYBE]/' "$tmp_dir/valid-pass.md" >"$tmp_dir/bad-verdict.md"
expect_fail "invalid verdict token" "$tmp_dir/bad-verdict.md" "first non-empty line must be"

sed 's/- patch_id: .*/- patch_id: `deadbeef`/' "$tmp_dir/valid-pass.md" >"$tmp_dir/bad-patch-id.md"
expect_fail "short patch_id" "$tmp_dir/bad-patch-id.md" "invalid patch_id line"

sed 's/- head_sha: .*/- head_sha: `not-a-sha`/' "$tmp_dir/valid-pass.md" >"$tmp_dir/bad-head-sha.md"
expect_fail "invalid head_sha" "$tmp_dir/bad-head-sha.md" "invalid head_sha line"

sed "s/- patch_id: \`$pid1\`/- patch_id: \`$pid1\`\n- rebase_of: \`$sha1\` (delete unless rebase carry-forward)/" \
  "$tmp_dir/valid-pass.md" >"$tmp_dir/bad-rebase-boilerplate.md"
expect_fail "leftover rebase_of boilerplate" "$tmp_dir/bad-rebase-boilerplate.md" "invalid rebase_of line"

sed '/<summary>.*<\/summary>/d' "$tmp_dir/valid-pass.md" >"$tmp_dir/bad-no-summary.md"
expect_fail "details missing summary" "$tmp_dir/bad-no-summary.md" "missing non-empty '<summary>"

sed '/^- \*\*L3:\*\*/d' "$tmp_dir/valid-pass.md" >"$tmp_dir/bad-missing-l3-summary.md"
expect_fail "summary missing L3 line" "$tmp_dir/bad-missing-l3-summary.md" "missing concise verdict lines for: L3"

sed '/^### Runtime L3 Evidence$/i\
$ uv run pytest -v\
' "$tmp_dir/valid-pass.md" >"$tmp_dir/bad-shell-prompt.md"
expect_fail "shell prompt in top fold" "$tmp_dir/bad-shell-prompt.md" "shell prompt command line belongs inside <details>"

sed 's/- Coverage: .*/- Coverage: N\/A — skipped/' "$tmp_dir/valid-pass.md" >"$tmp_dir/bad-coverage-na.md"
expect_fail "independent Coverage N/A" "$tmp_dir/bad-coverage-na.md" "'- Coverage:' cannot be N/A"

sed 's/- Metrics: .*/- Metrics: TBD/' "$tmp_dir/valid-pass.md" >"$tmp_dir/bad-metrics-tbd.md"
expect_fail "independent Metrics TBD" "$tmp_dir/bad-metrics-tbd.md" "'- Metrics:' cannot be empty or bare stub"

sed 's/- Execution: blocked (.*)/- Execution: blocked/' \
  "$tmp_dir/valid-fail-blocked.md" >"$tmp_dir/bad-blocked-no-reason.md"
expect_fail "blocked without reason" "$tmp_dir/bad-blocked-no-reason.md" "'blocked' requires a non-empty reason"

sed '/^- Execution:/d' "$tmp_dir/valid-pass.md" >"$tmp_dir/bad-missing-execution.md"
expect_fail "missing Execution field" "$tmp_dir/bad-missing-execution.md" "missing '- Execution:' field"

sed 's/- \*\*L5:\*\* .*/- **L5:** Inspect the collapsed `<details>` and `<summary>` audit section before merge./' \
  "$tmp_dir/valid-pass.md" >"$tmp_dir/valid-inline-backtick-details.md"
expect_pass "valid verdict mentioning <details> in inline backticks" "$tmp_dir/valid-inline-backtick-details.md"

cat >"$tmp_dir/bad-bypass-inline-details.md" <<EOF
[VERDICT: PASS]
- head_sha: \`$sha1\`
- patch_id: \`$pid1\`

### Summary (L1–L5)

- **L1:** OK.
- **L2:** OK.
- **L3:** OK.
- **L4:** OK.
- **L5:** None.

### Runtime L3 Evidence

- Execution: independent
- Coverage: 3 scenarios across 2 seeds.
- Metrics: 6/6 passed.
- Visuals: N/A — pure CLI tool.

### Findings / Follow-ups

- \`None.\`

### Remaining Human L5 Acceptance

- None. Note: \`<details><summary>fake</summary></details>\`

\`\`\`bash
uv run pytest -v && bash scripts/all.sh
\`\`\`
EOF
rc=0
bash "$script" "$tmp_dir/bad-bypass-inline-details.md" >"$tmp_dir/out" 2>"$tmp_dir/err" || rc=$?
[[ "$rc" == 1 ]] || fail "inline backtick details bypass expected exit 1, got $rc"
grep -q "missing collapsible '<details>" "$tmp_dir/err" || fail "inline backtick bypass missing layout error: $(cat "$tmp_dir/err")"
grep -q "fenced code blocks are forbidden outside <details>" "$tmp_dir/err" || fail "inline backtick bypass missing fence error: $(cat "$tmp_dir/err")"

cat >"$tmp_dir/bad-fence-after-details.md" <<EOF
$(cat "$tmp_dir/valid-pass.md")

\`\`\`bash
uv run pytest -v && bash scripts/all.sh
\`\`\`
EOF
expect_fail "uncollapsed fenced block after </details>" "$tmp_dir/bad-fence-after-details.md" "fenced code blocks are forbidden outside <details>"

sed 's/<summary>Coordinator Audit Details<\/summary>/`<summary>Coordinator Audit Details<\/summary>`/' \
  "$tmp_dir/valid-pass.md" >"$tmp_dir/bad-backtick-summary.md"
expect_fail "summary only inside inline backticks" "$tmp_dir/bad-backtick-summary.md" "missing non-empty '<summary>"

sed 's/- Execution: independent/- Execution: independent-fake/' \
  "$tmp_dir/valid-pass.md" >"$tmp_dir/bad-exec-independent-fake.md"
expect_fail "Execution independent-fake rejected" "$tmp_dir/bad-exec-independent-fake.md" "invalid Execution value"

sed 's/- Execution: not-applicable (.*)/- Execution: not-applicable-fake (docs only)/' \
  "$tmp_dir/valid-not-applicable.md" >"$tmp_dir/bad-exec-na-fake.md"
expect_fail "Execution not-applicable-fake rejected" "$tmp_dir/bad-exec-na-fake.md" "invalid Execution value"

sed 's/- Execution: blocked (.*)/- Execution: blocked-fake (GPU busy)/' \
  "$tmp_dir/valid-fail-blocked.md" >"$tmp_dir/bad-exec-blocked-fake.md"
expect_fail "Execution blocked-fake rejected" "$tmp_dir/bad-exec-blocked-fake.md" "invalid Execution value"

cat >"$tmp_dir/repro-blocking-under-pass-notes.md" <<EOF
[VERDICT: PASS+NOTES]
- head_sha: \`$sha1\`
- patch_id: \`$pid1\`

### Summary (L1–L5)

- **L1:** Module boundaries and static import checks pass.
- **L2:** Automated unit, format, and lint checks pass on the PR head.
- **L3:** Independent multi-view runtime verification ran across 2 representative scenes and 3 seeds.
- **L4:** Diff stays inside the confirmed files and docs remain clean.
- **L5:** Inspect the attached visual renders before deciding whether to merge.

### Runtime L3 Evidence

- Execution: independent
- Coverage: 2 representative scenes (single-instance and multi-instance) across 3 randomized seeds each.
- Metrics: 6/6 runs completed; multi-instance seed 3 merged two adjacent objects into a 0.2025 m bounding box (violating the < 0.01 m geometry contract).
- Visuals: ![Multi-view mask and bounding-box contact sheet](./l3-contact-sheet.png)

### Findings / Follow-ups

- Blocking (\`FAIL\` only): \`src/perception/pipeline.py:751\` — per-view top-1 selection merges distinct instances across cameras on multi-instance seed 3, expanding the bounding box to 0.2025 m and violating the < 0.01 m Done contract.

### Remaining Human L5 Acceptance

- Review the attached contact sheet after the blocking defect is resolved.

<details>
<summary>Coordinator Audit Details</summary>

#### Commands & Exit Codes

- (L2) \`uv run pytest -v\` — exit \`0\`: 79 passed
- (L3) \`./scripts/run_l3.sh --seeds 3\` — exit \`0\`: 6/6 completed with bounding-box defect on multi-instance seed 3

</details>
EOF
expect_fail "blocking finding downgraded to PASS+NOTES" "$tmp_dir/repro-blocking-under-pass-notes.md" "cannot issue '\[VERDICT: PASS\+NOTES\]' when '### Findings / Follow-ups' contains Blocking finding\(s\).*use '\[VERDICT: FAIL\]'"

sed 's/^\[VERDICT: PASS+NOTES\]$/[VERDICT: FAIL]/' \
  "$tmp_dir/repro-blocking-under-pass-notes.md" >"$tmp_dir/repro-blocking-proper-fail.md"
expect_pass "blocking finding with FAIL verdict passes" "$tmp_dir/repro-blocking-proper-fail.md"

sed 's/^\[VERDICT: PASS+NOTES\]$/[VERDICT: PASS]/' \
  "$tmp_dir/repro-blocking-under-pass-notes.md" >"$tmp_dir/bad-blocking-under-pass.md"
expect_fail "blocking finding under PASS" "$tmp_dir/bad-blocking-under-pass.md" "cannot issue '\[VERDICT: PASS\]' when '### Findings / Follow-ups' contains Blocking finding\(s\).*use '\[VERDICT: FAIL\]'"

cat >"$tmp_dir/bad-mixed-blocking-and-nonblocking-pass-notes.md" <<EOF
$(sed '/^- Blocking /a\
- Non-blocking (`PASS+NOTES`): `src/cli.py:18` — minor formatting cleanup (follow-up: `#99`)' "$tmp_dir/repro-blocking-under-pass-notes.md")
EOF
expect_fail "PASS+NOTES with both Blocking and Non-blocking findings" "$tmp_dir/bad-mixed-blocking-and-nonblocking-pass-notes.md" "cannot issue '\[VERDICT: PASS\+NOTES\]' when '### Findings / Follow-ups' contains Blocking finding\(s\).*use '\[VERDICT: FAIL\]'"

sed 's/^\[VERDICT: PASS+NOTES\]$/[VERDICT: FAIL]/' \
  "$tmp_dir/bad-mixed-blocking-and-nonblocking-pass-notes.md" >"$tmp_dir/valid-fail-with-blocking-and-nonblocking.md"
expect_pass "FAIL with both Blocking and Non-blocking findings passes" "$tmp_dir/valid-fail-with-blocking-and-nonblocking.md"

sed 's/^\[VERDICT: PASS\]$/[VERDICT: FAIL]/' \
  "$tmp_dir/valid-pass.md" >"$tmp_dir/bad-fail-only-none.md"
expect_fail "FAIL with only None in Findings" "$tmp_dir/bad-fail-only-none.md" "'\[VERDICT: FAIL\]' requires at least one non-empty Blocking finding"

sed '/^- `None\.`$/d' "$tmp_dir/bad-fail-only-none.md" >"$tmp_dir/bad-fail-empty-findings.md"
expect_fail "FAIL with empty Findings" "$tmp_dir/bad-fail-empty-findings.md" "'\[VERDICT: FAIL\]' requires at least one non-empty Blocking finding"

sed 's/^\[VERDICT: PASS+NOTES\]$/[VERDICT: FAIL]/' \
  "$tmp_dir/valid-pass-na-visual.md" >"$tmp_dir/bad-fail-only-nonblocking.md"
expect_fail "FAIL with only Non-blocking finding" "$tmp_dir/bad-fail-only-nonblocking.md" "'\[VERDICT: FAIL\]' requires at least one non-empty Blocking finding"

sed 's/^- Blocking .*/- Blocking (`FAIL` only): None./' \
  "$tmp_dir/valid-fail-blocked.md" >"$tmp_dir/bad-fail-stub-blocking.md"
expect_fail "FAIL with stub Blocking finding" "$tmp_dir/bad-fail-stub-blocking.md" "Blocking finding cannot be empty or bare stub"

sed 's/^\[VERDICT: PASS\]$/[VERDICT: PASS+NOTES]/' \
  "$tmp_dir/valid-pass.md" >"$tmp_dir/bad-pass-notes-no-nonblocking.md"
expect_fail "PASS+NOTES with only None in Findings" "$tmp_dir/bad-pass-notes-no-nonblocking.md" "'\[VERDICT: PASS\+NOTES\]' requires at least one Non-blocking finding"

sed 's/ (follow-up: `#99`)//' \
  "$tmp_dir/valid-pass-na-visual.md" >"$tmp_dir/bad-pass-notes-missing-followup.md"
expect_fail "PASS+NOTES Non-blocking missing follow-up" "$tmp_dir/bad-pass-notes-missing-followup.md" "requires a valid 'follow-up:' issue reference"

sed 's/(follow-up: `#99`)/(follow-up: TBD)/' \
  "$tmp_dir/valid-pass-na-visual.md" >"$tmp_dir/bad-pass-notes-stub-followup.md"
expect_fail "PASS+NOTES Non-blocking stub follow-up" "$tmp_dir/bad-pass-notes-stub-followup.md" "requires a valid 'follow-up:' issue reference"

sed '/^- Non-blocking /a\
- Non-blocking (`PASS+NOTES`): `src/cli.py:44` — second note without link' \
  "$tmp_dir/valid-pass-na-visual.md" >"$tmp_dir/bad-pass-notes-second-missing-followup.md"
expect_fail "PASS+NOTES second Non-blocking missing follow-up" "$tmp_dir/bad-pass-notes-second-missing-followup.md" "requires a valid 'follow-up:' issue reference"

sed 's/^\[VERDICT: PASS+NOTES\]$/[VERDICT: PASS]/' \
  "$tmp_dir/valid-pass-na-visual.md" >"$tmp_dir/bad-pass-with-nonblocking.md"
expect_fail "PASS with Non-blocking finding" "$tmp_dir/bad-pass-with-nonblocking.md" "cannot issue '\[VERDICT: PASS\]' when '### Findings / Follow-ups' contains Non-blocking finding\(s\).*use '\[VERDICT: PASS\+NOTES\]'"

sed 's/^- Blocking (`FAIL` only):/- **Blocking:**/' \
  "$tmp_dir/valid-fail-blocked.md" >"$tmp_dir/valid-fail-bold-blocking.md"
expect_pass "FAIL with bold Blocking label" "$tmp_dir/valid-fail-bold-blocking.md"

sed 's/(follow-up: `#99`)/(follow-up: owner\/repo#104)/' \
  "$tmp_dir/valid-pass-na-visual.md" >"$tmp_dir/valid-pass-notes-cross-repo-followup.md"
expect_pass "PASS+NOTES with cross-repo follow-up reference" "$tmp_dir/valid-pass-notes-cross-repo-followup.md"

sed 's/(follow-up: `#99`)/(follow-up: https:\/\/github.com\/org\/repo\/issues\/104)/' \
  "$tmp_dir/valid-pass-na-visual.md" >"$tmp_dir/valid-pass-notes-url-followup.md"
expect_pass "PASS+NOTES with URL follow-up reference" "$tmp_dir/valid-pass-notes-url-followup.md"

sed 's/ (follow-up: `#99`)/\
  (follow-up: `#99`)/' \
  "$tmp_dir/valid-pass-na-visual.md" >"$tmp_dir/valid-pass-notes-multiline-followup.md"
expect_pass "PASS+NOTES with wrapped continuation follow-up" "$tmp_dir/valid-pass-notes-multiline-followup.md"

sed 's/^- `None\.`$/- `None.` — verified zero `Blocking` or `Non-blocking` defects./' \
  "$tmp_dir/valid-pass.md" >"$tmp_dir/valid-pass-backticked-keywords.md"
expect_pass "PASS mentioning Blocking and Non-blocking in inline backticks" "$tmp_dir/valid-pass-backticked-keywords.md"

sed 's/^- Blocking (`FAIL` only):/- `Blocking`:/' \
  "$tmp_dir/valid-fail-blocked.md" >"$tmp_dir/bad-fail-backticked-blocking.md"
expect_fail "FAIL with only backticked Blocking keyword" "$tmp_dir/bad-fail-backticked-blocking.md" "'\[VERDICT: FAIL\]' requires at least one non-empty Blocking finding"

sed 's/(follow-up: `#99`)/mentioning `follow-up: #99` format/' \
  "$tmp_dir/valid-pass-na-visual.md" >"$tmp_dir/bad-pass-notes-backticked-followup.md"
expect_fail "PASS+NOTES with follow-up only inside inline backticks" "$tmp_dir/bad-pass-notes-backticked-followup.md" "requires a valid 'follow-up:' issue reference"

cat >"$tmp_dir/bad-fail-fenced-blocking.md" <<EOF
[VERDICT: FAIL]
- head_sha: \`$sha1\`
- patch_id: \`$pid1\`

### Summary (L1–L5)

- **L1:** OK.
- **L2:** OK.
- **L3:** Failed.
- **L4:** OK.
- **L5:** None.

### Runtime L3 Evidence

- Execution: blocked (worker offline)
- Coverage: Not executed.
- Metrics: Not collected.
- Visuals: N/A — blocked before execution.

### Findings / Follow-ups

\`\`\`text
- Blocking: \`src/runner.py:1\` — fake finding hidden in fenced block
\`\`\`

### Remaining Human L5 Acceptance

- None.

<details>
<summary>Coordinator Audit Details</summary>

#### Commands & Exit Codes

- (L2) \`uv run pytest -v\` — exit \`0\`

</details>
EOF
rc=0
bash "$script" "$tmp_dir/bad-fail-fenced-blocking.md" >"$tmp_dir/out" 2>"$tmp_dir/err" || rc=$?
[[ "$rc" == 1 ]] || fail "fenced Blocking bypass expected exit 1, got $rc"
grep -q "fenced code blocks are forbidden outside <details>" "$tmp_dir/err" ||
  fail "fenced Blocking bypass missing fence error: $(cat "$tmp_dir/err")"
grep -Eq "'\[VERDICT: FAIL\]' requires at least one non-empty Blocking finding" "$tmp_dir/err" ||
  fail "fenced Blocking bypass missing findings error: $(cat "$tmp_dir/err")"

sed '/^#### Code Audit & Evidence Notes$/a\
\
- Blocking: `src/core.py:9` — historical example discussed only inside collapsed audit details' \
  "$tmp_dir/valid-pass.md" >"$tmp_dir/valid-pass-blocking-inside-details.md"
expect_pass "PASS ignores Blocking text inside collapsed details" "$tmp_dir/valid-pass-blocking-inside-details.md"

sed 's/^- `None\.`$/  - Blocking (`FAIL` only): `src\/core.py:12` — 2-space indented blocking defect/' \
  "$tmp_dir/valid-pass.md" >"$tmp_dir/bad-pass-2space-blocking.md"
expect_fail "PASS with 2-space indented Blocking" "$tmp_dir/bad-pass-2space-blocking.md" "cannot issue '\[VERDICT: PASS\]'.*Blocking.*use '\[VERDICT: FAIL\]'"

sed 's/^\[VERDICT: PASS\]$/[VERDICT: FAIL]/' \
  "$tmp_dir/bad-pass-2space-blocking.md" >"$tmp_dir/valid-fail-2space-blocking.md"
expect_pass "FAIL with 2-space indented Blocking passes" "$tmp_dir/valid-fail-2space-blocking.md"

sed 's/^- Non-blocking .*/   - Blocking (`FAIL` only): `src\/core.py:12` — 3-space indented blocking defect/' \
  "$tmp_dir/valid-pass-na-visual.md" >"$tmp_dir/bad-pass-notes-3space-blocking.md"
expect_fail "PASS+NOTES with 3-space indented Blocking" "$tmp_dir/bad-pass-notes-3space-blocking.md" "cannot issue '\[VERDICT: PASS\+NOTES\]'.*Blocking.*use '\[VERDICT: FAIL\]'"

printf '%s\n' "$(sed 's/^- Non-blocking .*//' "$tmp_dir/valid-pass-na-visual.md")" >"$tmp_dir/tmp-tab-base.md"
awk '/^### Findings \/ Follow-ups$/ { print; print ""; print "\t- Blocking (`FAIL` only): `src/core.py:12` — tab-indented blocking defect"; next } { print }' \
  "$tmp_dir/tmp-tab-base.md" >"$tmp_dir/bad-pass-notes-tab-blocking.md"
expect_fail "PASS+NOTES with tab-indented Blocking" "$tmp_dir/bad-pass-notes-tab-blocking.md" "cannot issue '\[VERDICT: PASS\+NOTES\]'.*Blocking.*use '\[VERDICT: FAIL\]'"

sed 's/^- Non-blocking .*/- L3 defects:\
  - Blocking (`FAIL` only): `src\/core.py:12` — nested blocking defect/' \
  "$tmp_dir/valid-pass-na-visual.md" >"$tmp_dir/bad-pass-notes-nested-blocking.md"
expect_fail "PASS+NOTES with nested Blocking sub-bullet" "$tmp_dir/bad-pass-notes-nested-blocking.md" "cannot issue '\[VERDICT: PASS\+NOTES\]'.*Blocking.*use '\[VERDICT: FAIL\]'"

sed 's/^\[VERDICT: PASS+NOTES\]$/[VERDICT: FAIL]/' \
  "$tmp_dir/bad-pass-notes-nested-blocking.md" >"$tmp_dir/valid-fail-nested-blocking.md"
expect_pass "FAIL with nested Blocking sub-bullet passes" "$tmp_dir/valid-fail-nested-blocking.md"

sed 's/^- `None\.`$/- Follow-ups:\
  - Non-blocking (`PASS+NOTES`): `src\/cli.py:18` — nested follow-up (follow-up: `#1`)/' \
  "$tmp_dir/valid-pass.md" >"$tmp_dir/bad-pass-nested-nonblocking.md"
expect_fail "PASS with nested Non-blocking sub-bullet" "$tmp_dir/bad-pass-nested-nonblocking.md" "cannot issue '\[VERDICT: PASS\]'.*Non-blocking.*use '\[VERDICT: PASS\+NOTES\]'"

sed 's/^- Non-blocking .*/+ Blocking (`FAIL` only): `src\/core.py:12` — plus-bullet blocking defect/' \
  "$tmp_dir/valid-pass-na-visual.md" >"$tmp_dir/bad-pass-notes-plus-blocking.md"
expect_fail "PASS+NOTES with plus-marker Blocking" "$tmp_dir/bad-pass-notes-plus-blocking.md" "cannot issue '\[VERDICT: PASS\+NOTES\]'.*Blocking.*use '\[VERDICT: FAIL\]'"

sed 's/^- Non-blocking .*/1) Blocking (`FAIL` only): `src\/core.py:12` — ordered-paren blocking defect/' \
  "$tmp_dir/valid-pass-na-visual.md" >"$tmp_dir/bad-pass-notes-ordered-paren-blocking.md"
expect_fail "PASS+NOTES with ordered 1) Blocking" "$tmp_dir/bad-pass-notes-ordered-paren-blocking.md" "cannot issue '\[VERDICT: PASS\+NOTES\]'.*Blocking.*use '\[VERDICT: FAIL\]'"

sed 's/^- Blocking .*/- Blocking (`FAIL` only):\
  - `src\/runner.py:1` — detail listed on indented child bullet/' \
  "$tmp_dir/valid-fail-blocked.md" >"$tmp_dir/valid-fail-child-detail.md"
expect_pass "FAIL with Blocking body in indented child bullet" "$tmp_dir/valid-fail-child-detail.md"

sed 's/ (follow-up: `#99`)/\
  - follow-up: `#99`/' \
  "$tmp_dir/valid-pass-na-visual.md" >"$tmp_dir/valid-pass-notes-child-followup.md"
expect_pass "PASS+NOTES with follow-up in indented child bullet" "$tmp_dir/valid-pass-notes-child-followup.md"

sed 's/^- Blocking (`FAIL` only):/- Blocking (`_segment_target_views()`):/' \
  "$tmp_dir/valid-fail-blocked.md" >"$tmp_dir/valid-fail-paren-code.md"
expect_pass "FAIL with inline-code parens inside Blocking qualifier" "$tmp_dir/valid-fail-paren-code.md"

sed 's/^- Non-blocking (`PASS+NOTES`):/- Non-blocking (`_segment_target_views()`):/' \
  "$tmp_dir/valid-pass-na-visual.md" >"$tmp_dir/valid-pass-notes-paren-code.md"
expect_pass "PASS+NOTES with inline-code parens inside Non-blocking qualifier" "$tmp_dir/valid-pass-notes-paren-code.md"

sed 's/^- Non-blocking .*/- Blocking：`src\/core.py:12` — 全角冒号阻塞缺陷/' \
  "$tmp_dir/valid-pass-na-visual.md" >"$tmp_dir/bad-pass-notes-fullwidth-colon-blocking.md"
expect_fail "PASS+NOTES with full-width colon Blocking" "$tmp_dir/bad-pass-notes-fullwidth-colon-blocking.md" "cannot issue '\[VERDICT: PASS\+NOTES\]'.*Blocking.*use '\[VERDICT: FAIL\]'"

sed 's/^- Non-blocking .*/- Non-blocking（`PASS+NOTES`）：`src\/cli.py:18` — 建议后续优化（follow-up：`#99`）/' \
  "$tmp_dir/valid-pass-na-visual.md" >"$tmp_dir/valid-pass-notes-fullwidth.md"
expect_pass "PASS+NOTES with full-width colon and parens" "$tmp_dir/valid-pass-notes-fullwidth.md"

sed 's/^- Non-blocking .*/- Non-blocking（`PASS+NOTES`）：`src\/cli.py:18` — 建议（follow-up：TBD）参考 #99/' \
  "$tmp_dir/valid-pass-na-visual.md" >"$tmp_dir/bad-pass-notes-fullwidth-stub-followup.md"
expect_fail "PASS+NOTES with full-width stub follow-up" "$tmp_dir/bad-pass-notes-fullwidth-stub-followup.md" "requires a valid 'follow-up:' issue reference"

sed 's/^- Non-blocking .*/- [Blocking]: `src\/core.py:12` — bracketed blocking defect/' \
  "$tmp_dir/valid-pass-na-visual.md" >"$tmp_dir/bad-pass-notes-bracket-blocking.md"
expect_fail "PASS+NOTES with [Blocking]: tag" "$tmp_dir/bad-pass-notes-bracket-blocking.md" "cannot issue '\[VERDICT: PASS\+NOTES\]'.*Blocking.*use '\[VERDICT: FAIL\]'"

sed 's/^- `None\.`$/- [Blocking] `src\/core.py:12` — bracketed blocking without colon/' \
  "$tmp_dir/valid-pass.md" >"$tmp_dir/bad-pass-bracket-blocking-nocolon.md"
expect_fail "PASS with [Blocking] tag without colon" "$tmp_dir/bad-pass-bracket-blocking-nocolon.md" "cannot issue '\[VERDICT: PASS\]'.*Blocking.*use '\[VERDICT: FAIL\]'"

sed 's/^\[VERDICT: PASS\]$/[VERDICT: FAIL]/' \
  "$tmp_dir/bad-pass-bracket-blocking-nocolon.md" >"$tmp_dir/valid-fail-bracket-blocking.md"
expect_pass "FAIL with [Blocking] tag passes" "$tmp_dir/valid-fail-bracket-blocking.md"

sed 's/^- Non-blocking (`PASS+NOTES`):/- [Non-blocking]:/' \
  "$tmp_dir/valid-pass-na-visual.md" >"$tmp_dir/valid-pass-notes-bracket.md"
expect_pass "PASS+NOTES with [Non-blocking]: tag passes" "$tmp_dir/valid-pass-notes-bracket.md"

sed 's/^- `None\.`$/- [Blocking](https:\/\/example.com\/notes) link is informational only (`None.`)./' \
  "$tmp_dir/valid-pass.md" >"$tmp_dir/valid-pass-markdown-link-blocking.md"
expect_pass "PASS with [Blocking](url) markdown link is not misclassified" "$tmp_dir/valid-pass-markdown-link-blocking.md"

sed 's/^- `None\.`$/- Blocking-issue count is zero (`None.`)./' \
  "$tmp_dir/valid-pass.md" >"$tmp_dir/valid-pass-hyphenated-blocking.md"
expect_pass "PASS with hyphenated Blocking-issue prose is not misclassified" "$tmp_dir/valid-pass-hyphenated-blocking.md"

sed 's/^- `None\.`$/- Non-blocking-style helper verified cleanly (`None.`)./' \
  "$tmp_dir/valid-pass.md" >"$tmp_dir/valid-pass-hyphenated-nonblocking.md"
expect_pass "PASS with hyphenated Non-blocking-style prose is not misclassified" "$tmp_dir/valid-pass-hyphenated-nonblocking.md"

cat >"$tmp_dir/bad-post-details-findings-section.md" <<EOF
$(cat "$tmp_dir/valid-pass.md")

### Findings / Follow-ups

- Blocking: \`src/core.py:99\` — hidden after closing details tag
EOF
rc=0
bash "$script" "$tmp_dir/bad-post-details-findings-section.md" >"$tmp_dir/out" 2>"$tmp_dir/err" || rc=$?
[[ "$rc" == 1 ]] || fail "post-details Findings section expected exit 1, got $rc"
grep -q "must appear above <details>, not after </details>" "$tmp_dir/err" ||
  fail "post-details Findings missing layout error: $(cat "$tmp_dir/err")"
grep -Eq "cannot issue '\[VERDICT: PASS\]'.*Blocking.*use '\[VERDICT: FAIL\]'" "$tmp_dir/err" ||
  fail "post-details Findings missing findings error: $(cat "$tmp_dir/err")"

cat >"$tmp_dir/bad-post-details-bare-blocking.md" <<EOF
$(cat "$tmp_dir/valid-pass.md")

- Blocking: \`src/core.py:99\` — bare blocking finding after closing details tag
EOF
rc=0
bash "$script" "$tmp_dir/bad-post-details-bare-blocking.md" >"$tmp_dir/out" 2>"$tmp_dir/err" || rc=$?
[[ "$rc" == 1 ]] || fail "post-details bare Blocking expected exit 1, got $rc"
grep -q "must appear in '### Findings / Follow-ups' above <details>, not after </details>" "$tmp_dir/err" ||
  fail "post-details bare Blocking missing placement error: $(cat "$tmp_dir/err")"
grep -Eq "cannot issue '\[VERDICT: PASS\]'.*Blocking.*use '\[VERDICT: FAIL\]'" "$tmp_dir/err" ||
  fail "post-details bare Blocking missing findings error: $(cat "$tmp_dir/err")"

sed '/^### Remaining Human L5 Acceptance$/i\
### Findings / Follow-ups\
\
- `None.`\
' "$tmp_dir/valid-pass.md" >"$tmp_dir/bad-duplicate-top-findings.md"
expect_fail "duplicate Findings section above details" "$tmp_dir/bad-duplicate-top-findings.md" "duplicate section '### Findings / Follow-ups'"

echo "[OK] check-verdict.sh"
