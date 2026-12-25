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
- gates: \`PASS\`

### Runtime Evidence

- Execution: independent
- Tested: 3 representative tasks across 3 randomized seeds (9/9 passed, mean latency 42ms, 0 NaN values, 0 leaked processes).
- Not Covered (Gaps): None.
- Visuals: ![Depth and mask overlay](./l3-overlay.png)

### Findings / Follow-ups

- \`None.\`

### Human Decision

- Ready to merge after inspecting the rendered overlay above.
EOF
expect_pass "valid PASS independent with visual" "$tmp_dir/valid-pass.md"

sed "s|^- Tested: .*|- Tested: Audited owner GPU regression logs, metrics and keyframes at $sha1 (3/3 scenes passed); independently ran 2 held-out layouts and a missing-depth probe (2/2 completed, invalid input rejected).|" \
  "$tmp_dir/valid-pass.md" >"$tmp_dir/same-head-incremental.md"
expect_pass "same-head artifact audit plus independent held-out runs" "$tmp_dir/same-head-incremental.md"

cat "$tmp_dir/valid-pass.md" | bash "$script" - >/dev/null 2>"$tmp_dir/err" ||
  fail "stdin '-' mode failed: $(cat "$tmp_dir/err")"

cat >"$tmp_dir/valid-pass-na-visual.md" <<EOF
[VERDICT: PASS+NOTES]
- head_sha: \`$sha1\`
- patch_id: \`$pid1\`
- gates: \`PASS\`

### Runtime Evidence

- Execution: independent
- Tested: Valid payloads, malformed JSON, empty files, and repeated runs (6/6 exit codes matched; 0 temp files leaked).
- Not Covered (Gaps): Windows CRLF streaming over pipes was not exercised.
- Visuals: N/A — pure CLI text output with no visual artifact.

### Findings / Follow-ups

- Non-blocking (\`PASS+NOTES\`): \`src/cli.py:18\` — consider supporting colorized output (follow-up: \`#99\`)

### Human Decision

- Ready to merge; after merge, run \`bash scripts/install-skills.sh\` to sync local copies.
EOF
expect_pass "valid PASS+NOTES independent with Visuals N/A reason" "$tmp_dir/valid-pass-na-visual.md"

mkdir "$tmp_dir/bin"
cat >"$tmp_dir/bin/gh" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$@" >>"$CAPTURE.args"
cat >"$CAPTURE.body"
exit "${GH_EXIT:-0}"
STUB
chmod +x "$tmp_dir/bin/gh"
(
  export CAPTURE="$tmp_dir/comment" PATH="$tmp_dir/bin:$PATH"
  pr=https://github.com/example/tools/pull/4
  sed 's/ (follow-up: .*)$//' "$tmp_dir/valid-pass-na-visual.md" >"$tmp_dir/no-link.md"
  if bash "$script" "$tmp_dir/no-link.md" --post "$pr" 2>"$tmp_dir/error"; then fail 'posted without follow-up'; fi
  [[ ! -e $CAPTURE.args ]] || fail 'invalid verdict called gh'
  bash "$script" "$tmp_dir/valid-pass-na-visual.md" --post "$pr" --attach 'plot.png#Plot'
  cmp "$tmp_dir/valid-pass-na-visual.md" "$CAPTURE.body"
  [[ $(cat "$CAPTURE.args") == "$(printf '%s\n' pr comment "$pr" --body-file - --attach 'plot.png#Plot')" ]] || fail 'wrong PR or attachment'
  rc=0
  GH_EXIT=7 bash "$script" "$tmp_dir/valid-pass.md" --post "$pr" || rc=$?
  [[ $rc == 7 ]] || fail 'publication error swallowed'
)

cat >"$tmp_dir/valid-rebase.md" <<EOF
[VERDICT: PASS]
- head_sha: \`$sha2\`
- patch_id: \`$pid1\`
- rebase_of: \`$sha1\`
- gates: \`PASS (rebase carry-forward)\`

### Runtime Evidence

- Execution: rebase-carry-forward
- Tested: Carried forward from \`$sha1\` with identical stable patch-id (9/9 passed).
- Not Covered (Gaps): None beyond prior verdict on \`$sha1\`.
- Visuals: Carried forward from prior verdict comment on \`$sha1\`.

### Findings / Follow-ups

- \`None.\`

### Human Decision

- Ready to merge.
EOF
expect_pass "valid PASS rebase-carry-forward with rebase_of" "$tmp_dir/valid-rebase.md"

cat >"$tmp_dir/valid-not-applicable.md" <<EOF
[VERDICT: PASS]
- head_sha: \`$sha1\`
- patch_id: \`$pid1\`
- gates: \`static/tests PASS, runtime N/A\`

### Runtime Evidence

- Execution: not-applicable (docs-only Markdown change with no executable runtime path)
- Tested: N/A — no runtime code modified.
- Not Covered (Gaps): None.
- Visuals: N/A — static documentation diff only.

### Findings / Follow-ups

- \`None.\`

### Human Decision

- Ready to merge once prose clarity looks good.
EOF
expect_pass "valid PASS not-applicable with reason" "$tmp_dir/valid-not-applicable.md"

cat >"$tmp_dir/valid-fail-blocked.md" <<EOF
[VERDICT: FAIL]
- head_sha: \`$sha1\`
- patch_id: \`$pid1\`
- gates: \`static/tests PASS, runtime BLOCKED (GPU host unavailable)\`

### Runtime Evidence

- Execution: blocked (GPU host unavailable during verification window)
- Tested: Not executed.
- Not Covered (Gaps): All live GPU rollout scenarios remain unverified.
- Visuals: N/A — runtime verification blocked before rendering.

### Findings / Follow-ups

- Blocking (\`FAIL\` only): \`src/runner.py:1\` — required independent L3 verification could not execute due to unavailable GPU host.

### Human Decision

- Hold merge; re-run independent L3 verification once GPU capacity is available.
EOF
expect_pass "valid FAIL with Execution blocked" "$tmp_dir/valid-fail-blocked.md"

cat >"$tmp_dir/bad-with-details.md" <<EOF
$(cat "$tmp_dir/valid-pass.md")

<details>
<summary>Coordinator Audit Details</summary>

- (L2) passed

</details>
EOF
expect_fail "collapsible details block forbidden" "$tmp_dir/bad-with-details.md" "collapsible '<details>' audit blocks are forbidden"

sed 's/- Ready to merge.*/- Ready to merge; confirmed no `<details>` audit dump was emitted./' \
  "$tmp_dir/valid-pass.md" >"$tmp_dir/valid-inline-backtick-details.md"
expect_pass "valid verdict mentioning <details> in inline backticks" "$tmp_dir/valid-inline-backtick-details.md"

sed '/^- gates:/d' "$tmp_dir/valid-pass.md" >"$tmp_dir/bad-missing-gates.md"
expect_fail "missing gates header" "$tmp_dir/bad-missing-gates.md" "missing valid '- gates:"

sed 's|^- gates: .*|- gates: `static/tests FAIL (3 unit tests)`|' \
  "$tmp_dir/valid-pass.md" >"$tmp_dir/bad-pass-gates-fail.md"
expect_fail "PASS with FAIL in gates header" "$tmp_dir/bad-pass-gates-fail.md" "cannot issue '\[VERDICT: PASS\]' when '- gates:' reports failure or block"

sed 's/^- gates: .*/- gates: `runtime BLOCKED (offline)`/' \
  "$tmp_dir/valid-pass-na-visual.md" >"$tmp_dir/bad-pass-notes-gates-blocked.md"
expect_fail "PASS+NOTES with BLOCKED in gates header" "$tmp_dir/bad-pass-notes-gates-blocked.md" "cannot issue '\[VERDICT: PASS\+NOTES\]' when '- gates:' reports failure or block"

sed '/^### Runtime Evidence$/i\
### What Shipped\
\
- Duplicated PR summary prose.\
' "$tmp_dir/valid-pass.md" >"$tmp_dir/bad-what-shipped-forbidden.md"
expect_fail "What Shipped section forbidden" "$tmp_dir/bad-what-shipped-forbidden.md" "'### What Shipped' duplicates PR Summary and is forbidden"

sed 's|^- gates: .*|- gates: `PASS (ruff check robolab/eval tests/test_sim_service.py including TID251, uvx tach check, 72 offline unit tests, git lfs status, SPDX, DCO)`|' \
  "$tmp_dir/valid-pass.md" >"$tmp_dir/bad-long-gates.md"
expect_fail "verbose gates list rejected" "$tmp_dir/bad-long-gates.md" "'- gates:' is too long"

long_tested="$(python3 -c 'print("5 tasks (43 prims): " + ", ".join(f"obj_{i} -> objects/ycb/item_{i}.usd" for i in range(25)))')"
sed "s|^- Tested: .*|- Tested: $long_tested|" \
  "$tmp_dir/valid-pass.md" >"$tmp_dir/bad-long-tested.md"
expect_fail "verbose Tested entity enumeration rejected" "$tmp_dir/bad-long-tested.md" "'- Tested:' is too long"

sed 's/- Ready to merge.*/- None./' "$tmp_dir/valid-pass.md" >"$tmp_dir/bad-stub-l5.md"
expect_fail "stub Human Decision section" "$tmp_dir/bad-stub-l5.md" "'### Human Decision' must state"

sed '/^### Runtime Evidence$/i\
```bash\
uv run pytest -v\
```\
' "$tmp_dir/valid-pass.md" >"$tmp_dir/bad-fence.md"
expect_fail "fenced code block forbidden" "$tmp_dir/bad-fence.md" "fenced code blocks and raw log dumps are forbidden"

sed 's/- Tested: .*/- Tested: `uv run ruff check src\/ \&\& uv run pytest -v` passed all tests./' \
  "$tmp_dir/valid-pass.md" >"$tmp_dir/bad-chain.md"
expect_fail "chained command forbidden" "$tmp_dir/bad-chain.md" "chained shell commands|chained command"

sed 's/- Tested: .*/- Tested: `bash scripts\/check-all.sh` passed cleanly./' \
  "$tmp_dir/valid-pass.md" >"$tmp_dir/bad-cli.md"
expect_fail "raw CLI command forbidden outside L5" "$tmp_dir/bad-cli.md" "raw CLI command"

sed '/^### Runtime Evidence$/i\
$ uv run pytest -v\
' "$tmp_dir/valid-pass.md" >"$tmp_dir/bad-shell-prompt.md"
expect_fail "shell prompt forbidden" "$tmp_dir/bad-shell-prompt.md" "shell prompt command line is forbidden"

sed 's/9\/9 passed/<pass-rate>/' "$tmp_dir/valid-pass.md" >"$tmp_dir/bad-placeholder.md"
expect_fail "unreplaced placeholder" "$tmp_dir/bad-placeholder.md" "unreplaced template placeholder"

sed 's/- Tested: .*/- Tested: Audited same-head owner artifacts only; no independent run./' \
  "$tmp_dir/same-head-incremental.md" >"$tmp_dir/audit-only.md"
sed 's/- Execution: independent/- Execution: blocked (GPU occupied)/' \
  "$tmp_dir/audit-only.md" >"$tmp_dir/bad-pass-blocked.md"
expect_fail "PASS with Execution blocked" "$tmp_dir/bad-pass-blocked.md" "cannot issue '\[VERDICT: PASS\]' when runtime Execution is 'blocked'"

sed 's/^\[VERDICT: PASS\]$/[VERDICT: PASS+NOTES]/; s/- Execution: independent/- Execution: blocked (stub weights only)/' \
  "$tmp_dir/valid-pass.md" >"$tmp_dir/bad-pass-notes-blocked.md"
expect_fail "PASS+NOTES with Execution blocked" "$tmp_dir/bad-pass-notes-blocked.md" "cannot issue '\[VERDICT: PASS\+NOTES\]' when runtime Execution is 'blocked'"

sed '/^- rebase_of:/d' "$tmp_dir/valid-rebase.md" >"$tmp_dir/bad-rebase-no-header.md"
expect_fail "rebase-carry-forward without rebase_of" "$tmp_dir/bad-rebase-no-header.md" "requires a valid '- rebase_of:"

sed 's/- Execution: not-applicable (.*)/- Execution: not-applicable/' \
  "$tmp_dir/valid-not-applicable.md" >"$tmp_dir/bad-na-no-reason.md"
expect_fail "not-applicable without reason" "$tmp_dir/bad-na-no-reason.md" "'not-applicable' requires a non-empty reason"

sed 's/- Execution: independent/- Execution: skipped (reviewed owner artifacts)/' \
  "$tmp_dir/audit-only.md" >"$tmp_dir/bad-skipped-mode.md"
expect_fail "invalid Execution skipped" "$tmp_dir/bad-skipped-mode.md" "invalid Execution value"

sed 's/^- Tested: .*/- Tested:/' "$tmp_dir/same-head-incremental.md" >"$tmp_dir/bad-empty-tested.md"
expect_fail "independent with empty Tested" "$tmp_dir/bad-empty-tested.md" "requires non-empty '- Tested:'"

sed '/^- Tested:/d' "$tmp_dir/valid-pass.md" >"$tmp_dir/bad-missing-tested.md"
expect_fail "independent missing Tested" "$tmp_dir/bad-missing-tested.md" "requires non-empty '- Tested:'"

sed 's/- Tested: .*/- Tested: N\/A — skipped/' "$tmp_dir/valid-pass.md" >"$tmp_dir/bad-tested-na.md"
expect_fail "independent Tested N/A" "$tmp_dir/bad-tested-na.md" "'- Tested:' cannot be N/A"

sed 's/- Tested: .*/- Tested: TBD/' "$tmp_dir/valid-pass.md" >"$tmp_dir/bad-tested-tbd.md"
expect_fail "independent Tested TBD" "$tmp_dir/bad-tested-tbd.md" "'- Tested:' cannot be empty or bare stub"

sed '/^- Not Covered (Gaps):/d' "$tmp_dir/valid-pass.md" >"$tmp_dir/bad-missing-gaps.md"
expect_fail "independent missing Not Covered (Gaps)" "$tmp_dir/bad-missing-gaps.md" "requires non-empty '- Not Covered \(Gaps\):'"

sed 's/- Not Covered (Gaps): .*/- Not Covered (Gaps): TBD/' "$tmp_dir/valid-pass.md" >"$tmp_dir/bad-gaps-tbd.md"
expect_fail "independent Not Covered (Gaps) TBD" "$tmp_dir/bad-gaps-tbd.md" "'- Not Covered \(Gaps\):' cannot be empty or bare stub"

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
grep -q "missing valid '- gates:" "$tmp_dir/err" || fail "historical repro missing gates error"
grep -q "chained shell commands" "$tmp_dir/err" || fail "historical repro missing command-chain error"
grep -q "missing required section '### Runtime Evidence'" "$tmp_dir/err" || fail "historical repro missing Runtime L3 Evidence error"

cat >"$tmp_dir/repro-skipped-remote-rerun.md" <<EOF
[VERDICT: PASS]
- head_sha: \`$sha1\`
- patch_id: \`$pid1\`
- gates: \`static/tests PASS\`

### Runtime Evidence

- Execution: blocked (skipped remote re-run per offline review scope)
- Tested: Author reported 3/3 passed.
- Not Covered (Gaps): Live remote execution skipped.
- Visuals: N/A — offline audit only.

### Findings / Follow-ups

- \`None.\`

### Human Decision

- Sign off on live run before merge.
EOF
expect_fail "historical skipped remote re-run PASS" "$tmp_dir/repro-skipped-remote-rerun.md" "cannot issue '\[VERDICT: PASS\]' when runtime Execution is 'blocked'"

sed 's/- Execution: blocked (.*)/- Execution: independent/; s/- Tested: .*/- Tested: 3 tasks across 3 randomized seeds (9\/9 passed, 0 planner errors, clean teardown)./; s/- Not Covered (Gaps): .*/- Not Covered (Gaps): None./; s/- Visuals: .*/- Visuals: ![Rollout contact sheet](.\/rollout.png)/' \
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

sed 's/- Execution: blocked (.*)/- Execution: blocked/' \
  "$tmp_dir/valid-fail-blocked.md" >"$tmp_dir/bad-blocked-no-reason.md"
expect_fail "blocked without reason" "$tmp_dir/bad-blocked-no-reason.md" "'blocked' requires a non-empty reason"

sed '/^- Execution:/d' "$tmp_dir/valid-pass.md" >"$tmp_dir/bad-missing-execution.md"
expect_fail "missing Execution field" "$tmp_dir/bad-missing-execution.md" "missing '- Execution:' field"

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
- gates: \`PASS\`

### Runtime Evidence

- Execution: independent
- Tested: 2 representative scenes (single-instance and multi-instance) across 3 randomized seeds; multi-instance seed 3 merged two adjacent objects into a 0.2025 m bounding box (violating the < 0.01 m contract).
- Not Covered (Gaps): Occluded top-down lighting scenes.
- Visuals: ![Multi-view mask and bounding-box contact sheet](./l3-contact-sheet.png)

### Findings / Follow-ups

- Blocking (\`FAIL\` only): \`src/perception/pipeline.py:751\` — per-view top-1 selection merges distinct instances across cameras on multi-instance seed 3, expanding the bounding box to 0.2025 m and violating the < 0.01 m Done contract.

### Human Decision

- Hold merge until the blocking multi-instance defect is resolved.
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
- gates: \`static/tests PASS, runtime BLOCKED\`

### Runtime Evidence

- Execution: blocked (worker offline)
- Tested: Not executed.
- Not Covered (Gaps): All live runs skipped.
- Visuals: N/A — blocked before execution.

### Findings / Follow-ups

\`\`\`text
- Blocking: \`src/runner.py:1\` — fake finding hidden in fenced block
\`\`\`

### Human Decision

- Hold merge until worker is online.
EOF
rc=0
bash "$script" "$tmp_dir/bad-fail-fenced-blocking.md" >"$tmp_dir/out" 2>"$tmp_dir/err" || rc=$?
[[ "$rc" == 1 ]] || fail "fenced Blocking bypass expected exit 1, got $rc"
grep -q "fenced code blocks and raw log dumps are forbidden" "$tmp_dir/err" ||
  fail "fenced Blocking bypass missing fence error: $(cat "$tmp_dir/err")"
grep -Eq "'\[VERDICT: FAIL\]' requires at least one non-empty Blocking finding" "$tmp_dir/err" ||
  fail "fenced Blocking bypass missing findings error: $(cat "$tmp_dir/err")"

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

cat >"$tmp_dir/bad-duplicate-findings-section.md" <<EOF
$(cat "$tmp_dir/valid-pass.md")

### Findings / Follow-ups

- \`None.\`
EOF
expect_fail "duplicate Findings section rejected" "$tmp_dir/bad-duplicate-findings-section.md" "duplicate section '### Findings / Follow-ups'"

cat >"$tmp_dir/valid-fail-per-finding-visuals.md" <<EOF
[VERDICT: FAIL]
- head_sha: \`$sha1\`
- patch_id: \`$pid1\`
- gates: \`PASS\`

### Runtime Evidence

- Execution: independent
- Tested: 2 simulation scenes across 3 seeds; seed 2 clipped gripper into table and HUD overlapped status label.
- Not Covered (Gaps): Headless batch replay without GUI.
- Visuals:
  - Blocking (\`src/sim/render.py:88\`): ![Seed 2 gripper clip](./seed2-clip.png)
  - Non-blocking (\`src/ui/hud.tsx:42\`): ![HUD overlap](./hud-overlap.png)

### Findings / Follow-ups

- Blocking (\`FAIL\` only): \`src/sim/render.py:88\` — gripper clips table surface on seed 2 ([keyframe](./seed2-clip.png))
- Non-blocking (\`PASS+NOTES\`): \`src/ui/hud.tsx:42\` — HUD overlaps status label at 1280px ([screenshot](./hud-overlap.png), follow-up: \`#104\`)

### Human Decision

- Hold merge until the blocking seed 2 collision is fixed.
EOF
expect_pass "FAIL with indented per-finding visuals and finding visual links passes" "$tmp_dir/valid-fail-per-finding-visuals.md"

cat >"$tmp_dir/valid-pass-notes-per-finding-visual.md" <<EOF
[VERDICT: PASS+NOTES]
- head_sha: \`$sha1\`
- patch_id: \`$pid1\`
- gates: \`PASS\`

### Runtime Evidence

- Execution: independent
- Tested: 3 UI viewport widths (1280px, 1440px, 1920px); all interactions succeeded with minor label wrap at 1280px.
- Not Covered (Gaps): Mobile narrow viewports (< 768px).
- Visuals:
  - Non-blocking (\`src/ui/hud.tsx:42\`): ![HUD wrap at 1280px](./hud-wrap.png)

### Findings / Follow-ups

- Non-blocking (\`PASS+NOTES\`): \`src/ui/hud.tsx:42\` — status label wraps onto two lines at 1280px (visual: \`./hud-wrap.png\`, follow-up: \`#104\`)

### Human Decision

- Ready to merge; visual polish tracked in follow-up \`#104\`.
EOF
expect_pass "PASS+NOTES with indented per-finding visual and visual path + follow-up passes" "$tmp_dir/valid-pass-notes-per-finding-visual.md"

cat >"$tmp_dir/bad-indented-visuals-bare-na.md" <<EOF
[VERDICT: PASS]
- head_sha: \`$sha1\`
- patch_id: \`$pid1\`
- gates: \`PASS\`

### Runtime Evidence

- Execution: independent
- Tested: 3 CLI smoke tests (3/3 passed).
- Not Covered (Gaps): None.
- Visuals:
  - N/A

### Findings / Follow-ups

- \`None.\`

### Human Decision

- Ready to merge.
EOF
expect_fail "independent indented Visuals bare N/A rejected" "$tmp_dir/bad-indented-visuals-bare-na.md" "'- Visuals: N/A' must include a concrete reason"

cat >"$tmp_dir/bad-indented-visuals-double-na.md" <<EOF
[VERDICT: PASS]
- head_sha: \`$sha1\`
- patch_id: \`$pid1\`
- gates: \`PASS\`

### Runtime Evidence

- Execution: independent
- Tested: 3 CLI smoke tests (3/3 passed).
- Not Covered (Gaps): None.
- Visuals:
  - N/A
  - N/A

### Findings / Follow-ups

- \`None.\`

### Human Decision

- Ready to merge.
EOF
expect_fail "independent indented Visuals double bare N/A rejected" "$tmp_dir/bad-indented-visuals-double-na.md" "'- Visuals: N/A' must include a concrete reason"

cat >"$tmp_dir/bad-indented-visuals-double-tbd.md" <<EOF
[VERDICT: PASS]
- head_sha: \`$sha1\`
- patch_id: \`$pid1\`
- gates: \`PASS\`

### Runtime Evidence

- Execution: independent
- Tested: 3 CLI smoke tests (3/3 passed).
- Not Covered (Gaps): None.
- Visuals:
  - TBD
  - TBD

### Findings / Follow-ups

- \`None.\`

### Human Decision

- Ready to merge.
EOF
expect_fail "independent indented Visuals double TBD rejected" "$tmp_dir/bad-indented-visuals-double-tbd.md" "'- Visuals:' cannot be empty or bare stub"

cat >"$tmp_dir/bad-indented-visuals-na-plus-finding.md" <<EOF
[VERDICT: FAIL]
- head_sha: \`$sha1\`
- patch_id: \`$pid1\`
- gates: \`PASS\`

### Runtime Evidence

- Execution: independent
- Tested: 2 simulation scenes across 3 seeds.
- Not Covered (Gaps): None.
- Visuals:
  - N/A
  - Blocking (\`src/sim/render.py:88\`): ![Seed 2 clip](./a.png)

### Findings / Follow-ups

- Blocking (\`FAIL\` only): \`src/sim/render.py:88\` — gripper clips table on seed 2 ([keyframe](./a.png))

### Human Decision

- Hold merge until fixed.
EOF
expect_fail "independent indented Visuals bare N/A mixed with image rejected" "$tmp_dir/bad-indented-visuals-na-plus-finding.md" "'- Visuals: N/A' must include a concrete reason"

cat >"$tmp_dir/bad-indented-visuals-blank-line-prose.md" <<EOF
[VERDICT: PASS]
- head_sha: \`$sha1\`
- patch_id: \`$pid1\`
- gates: \`PASS\`

### Runtime Evidence

- Execution: independent
- Tested: 3 CLI smoke tests (3/3 passed).
- Not Covered (Gaps): None.
- Visuals:
  - N/A

Extra paragraph at column 0 should not act as a Visuals reason.

### Findings / Follow-ups

- \`None.\`

### Human Decision

- Ready to merge.
EOF
expect_fail "col-0 prose after blank line does not salvage bare N/A Visuals" "$tmp_dir/bad-indented-visuals-blank-line-prose.md" "'- Visuals: N/A' must include a concrete reason"

cat >"$tmp_dir/bad-indented-visuals-clobber-tested.md" <<EOF
[VERDICT: PASS]
- head_sha: \`$sha1\`
- patch_id: \`$pid1\`
- gates: \`PASS\`

### Runtime Evidence

- Execution: independent
- Tested: TBD
- Not Covered (Gaps): None.
- Visuals:
  - Tested: ![shot](./shot.png)

### Findings / Follow-ups

- \`None.\`

### Human Decision

- Ready to merge.
EOF
expect_fail "indented child starting with Tested: under Visuals does not clobber Tested field" "$tmp_dir/bad-indented-visuals-clobber-tested.md" "'- Tested:' cannot be empty or bare stub"

cat >"$tmp_dir/valid-indented-visuals-tested-label.md" <<EOF
[VERDICT: PASS]
- head_sha: \`$sha1\`
- patch_id: \`$pid1\`
- gates: \`PASS\`

### Runtime Evidence

- Execution: independent
- Tested: 2 UI flows across 2 seeds (4/4 passed).
- Not Covered (Gaps): None.
- Visuals:
  - Tested: ![shot](./shot.png)

### Findings / Follow-ups

- \`None.\`

### Human Decision

- Ready to merge.
EOF
expect_pass "indented child starting with Tested: under Visuals is accepted as a Visuals item" "$tmp_dir/valid-indented-visuals-tested-label.md"

cat >"$tmp_dir/bad-indented-tested-double-tbd.md" <<EOF
[VERDICT: PASS]
- head_sha: \`$sha1\`
- patch_id: \`$pid1\`
- gates: \`PASS\`

### Runtime Evidence

- Execution: independent
- Tested:
  - TBD
  - TBD
- Not Covered (Gaps): None.
- Visuals: ![Overlay](./overlay.png)

### Findings / Follow-ups

- \`None.\`

### Human Decision

- Ready to merge.
EOF
expect_fail "independent indented Tested double TBD rejected" "$tmp_dir/bad-indented-tested-double-tbd.md" "'- Tested:' cannot be empty or bare stub"

cat >"$tmp_dir/bad-indented-gaps-double-tbd.md" <<EOF
[VERDICT: PASS]
- head_sha: \`$sha1\`
- patch_id: \`$pid1\`
- gates: \`PASS\`

### Runtime Evidence

- Execution: independent
- Tested: 3 CLI smoke tests (3/3 passed).
- Not Covered (Gaps):
  - TBD
  - TBD
- Visuals: N/A — pure CLI text output.

### Findings / Follow-ups

- \`None.\`

### Human Decision

- Ready to merge.
EOF
expect_fail "independent indented Not Covered (Gaps) double TBD rejected" "$tmp_dir/bad-indented-gaps-double-tbd.md" "'- Not Covered \(Gaps\):' cannot be empty or bare stub"

cat >"$tmp_dir/bad-labelled-per-finding-bare-na.md" <<EOF
[VERDICT: FAIL]
- head_sha: \`$sha1\`
- patch_id: \`$pid1\`
- gates: \`PASS\`

### Runtime Evidence

- Execution: independent
- Tested: 2 simulation scenes across 3 seeds.
- Not Covered (Gaps): None.
- Visuals:
  - Blocking (\`src/sim/render.py:88\`): N/A

### Findings / Follow-ups

- Blocking (\`FAIL\` only): \`src/sim/render.py:88\` — parser failure on malformed scene file

### Human Decision

- Hold merge until fixed.
EOF
expect_fail "labelled per-finding bare N/A under Visuals rejected" "$tmp_dir/bad-labelled-per-finding-bare-na.md" "'- Visuals: N/A' must include a concrete reason"

cat >"$tmp_dir/valid-labelled-per-finding-na-reason.md" <<EOF
[VERDICT: FAIL]
- head_sha: \`$sha1\`
- patch_id: \`$pid1\`
- gates: \`PASS\`

### Runtime Evidence

- Execution: independent
- Tested: 2 CLI parser scenarios across 3 fixtures.
- Not Covered (Gaps): None.
- Visuals:
  - Blocking (\`src/sim/render.py:88\`): N/A — pure CLI parser behavior

### Findings / Follow-ups

- Blocking (\`FAIL\` only): \`src/sim/render.py:88\` — parser fails on malformed config (visual: \`N/A — pure CLI parser behavior\`)

### Human Decision

- Hold merge until parser fix lands.
EOF
expect_pass "labelled per-finding N/A with concrete reason under Visuals passes" "$tmp_dir/valid-labelled-per-finding-na-reason.md"

sed 's/^- Visuals:$/- Visuals: Per-finding overlays:/' \
  "$tmp_dir/valid-fail-per-finding-visuals.md" >"$tmp_dir/valid-visuals-intro-colon-children.md"
expect_pass "Visuals intro ending with colon followed by valid child bullets passes" "$tmp_dir/valid-visuals-intro-colon-children.md"

sed 's/: N\/A$/:/' \
  "$tmp_dir/bad-labelled-per-finding-bare-na.md" >"$tmp_dir/bad-labelled-per-finding-empty.md"
expect_fail "labelled per-finding empty value after colon under Visuals rejected" "$tmp_dir/bad-labelled-per-finding-empty.md" "'- Visuals:' cannot be empty or bare stub"

echo "[OK] check-verdict.sh"
