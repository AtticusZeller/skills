#!/usr/bin/env bash
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(cd "$here/../../.." && pwd)"
prepare="$here/prepare-eval.sh"
inspect="$here/inspect-transcript.py"

tmp_dir="$(mktemp -d /tmp/sandbox-work-XXXXXX)"
created_workspaces=()
cleanup() {
  rm -rf "$tmp_dir"
  for ws in "${created_workspaces[@]+"${created_workspaces[@]}"}"; do
    [[ -n "$ws" && "$ws" == /tmp/* ]] && rm -rf "$ws"
  done
}
trap cleanup EXIT

fail() { printf '[FAIL] %s\n' "$*" >&2; exit 1; }
expect_contains() {
  local label="$1" haystack="$2" needle="$3"
  grep -qF -- "$needle" <<<"$haystack" || fail "$label: expected [$needle] in:\n$haystack"
}

help_out="$(bash "$prepare" --help)"
expect_contains "prepare --help" "$help_out" "--blind"
inspect_help="$("$inspect" --help)"
expect_contains "inspect --help" "$inspect_help" "--transcript"

skill_a="$tmp_dir/src-skills/alpha-skill"
skill_b="$tmp_dir/src-skills/beta-skill"
mkdir -p "$skill_a/references" "$skill_b"
printf '%s\n' "---" "name: alpha-skill" "description: Alpha." "---" "# Alpha" >"$skill_a/SKILL.md"
printf 'ref-content\n' >"$skill_a/references/guide.md"
printf '%s\n' "---" "name: beta-skill" "description: Beta." "---" "# Beta" >"$skill_b/SKILL.md"

fixture_src="$tmp_dir/fixture"
mkdir -p "$fixture_src/.git" "$fixture_src/src"
printf 'secret-git-meta\n' >"$fixture_src/.git/HEAD"
printf 'APP_ENV=dev\n' >"$fixture_src/.env.example"
printf 'print("hi")\n' >"$fixture_src/src/app.py"

out="$(bash "$prepare" --slug demo --skill "$skill_a" --skill "$skill_b")"
ws1="$(sed -n 's/^workspace=//p' <<<"$out")"
mounted1="$(sed -n 's/^mounted_skills=//p' <<<"$out")"
created_workspaces+=("$ws1")
[[ "$ws1" == /tmp/skill-eval-demo-* ]] || fail "default workspace path mismatch: $ws1"
[[ "$mounted1" == "alpha-skill,beta-skill" ]] || fail "mounted_skills mismatch: $mounted1"
[[ -f "$ws1/.agents/skills/alpha-skill/SKILL.md" ]] || fail "alpha SKILL.md not mounted"
[[ -f "$ws1/.agents/skills/alpha-skill/references/guide.md" ]] || fail "alpha reference not mounted"
[[ -f "$ws1/.agents/skills/beta-skill/SKILL.md" ]] || fail "beta SKILL.md not mounted"
[[ -L "$ws1/.claude/skills/alpha-skill" ]] || fail "alpha claude symlink missing"
[[ -L "$ws1/.claude/skills/beta-skill" ]] || fail "beta claude symlink missing"
[[ -f "$ws1/.claude/skills/alpha-skill/SKILL.md" ]] || fail "alpha claude symlink broken"
[[ "$(readlink "$ws1/.claude/skills/alpha-skill")" == "../../.agents/skills/alpha-skill" ]] ||
  fail "unexpected symlink target: $(readlink "$ws1/.claude/skills/alpha-skill")"

ws2_dir="$tmp_dir/seeded-ws"
out2="$(bash "$prepare" --out-dir "$ws2_dir" --skill "$skill_a" --copy-from "$fixture_src" --git-init)"
ws2="$(sed -n 's/^workspace=//p' <<<"$out2")"
[[ "$ws2" == "$(python3 -c 'import os,sys; print(os.path.realpath(sys.argv[1]))' "$ws2_dir")" ]] ||
  fail "--out-dir workspace mismatch: $ws2"
[[ -f "$ws2/src/app.py" && -f "$ws2/.env.example" ]] || fail "--copy-from missed files"
[[ -d "$ws2/.git" ]] || fail "--git-init did not create .git"
[[ ! -f "$ws2/.git/HEAD" ]] || grep -qvF "secret-git-meta" "$ws2/.git/HEAD" ||
  fail "--copy-from copied source .git directory"
[[ -z "$(git -C "$ws2" status --porcelain)" ]] ||
  fail "--git-init workspace should have clean git status: $(git -C "$ws2" status --porcelain)"
git -C "$ws2" log --oneline -n 1 >/dev/null || fail "--git-init did not create initial commit"

for bad_slug in eval my-eval-run judge rubric-1 benchmark candidate arena score compare test-arm; do
  status=0
  bash "$prepare" --blind --slug "$bad_slug" --skill "$skill_a" >/dev/null 2>&1 || status=$?
  [[ "$status" -eq 2 ]] || fail "--blind should reject slug '$bad_slug' with exit 2 (got $status)"
done

bad_prompt="$tmp_dir/bad-prompt.txt"
printf 'Please grade this candidate against the rubric.\n' >"$bad_prompt"
status=0
bash "$prepare" --blind --slug arm-a --prompt-file "$bad_prompt" --skill "$skill_a" >/dev/null 2>&1 || status=$?
[[ "$status" -eq 2 ]] || fail "--blind should reject leak word in --prompt-file with exit 2 (got $status)"

status=0
bash "$prepare" --blind --out-dir "$tmp_dir/eval-arm" --skill "$skill_a" >/dev/null 2>&1 || status=$?
[[ "$status" -eq 2 ]] || fail "--blind should reject leak word in --out-dir with exit 2 (got $status)"
[[ ! -e "$tmp_dir/eval-arm" ]] || fail "rejected --out-dir must not be created"

clean_prompt="$tmp_dir/clean-prompt.txt"
printf 'Add a --json flag to the CLI and verify edge cases.\n' >"$clean_prompt"
out_blind="$(bash "$prepare" --blind --slug arm-a --prompt-file "$clean_prompt" --skill "$skill_a")"
ws_blind="$(sed -n 's/^workspace=//p' <<<"$out_blind")"
created_workspaces+=("$ws_blind")
[[ "$ws_blind" == /tmp/ws-arm-a-* ]] || fail "--blind workspace should use neutral prefix: $ws_blind"
[[ "$ws_blind" != *eval* ]] || fail "--blind workspace leaked 'eval': $ws_blind"

status=0
bash "$prepare" --out-dir "$repo_root/tmp-forbidden-sandbox" --skill "$skill_a" >/dev/null 2>&1 || status=$?
[[ "$status" -eq 2 ]] || fail "--out-dir inside repo must fail with exit 2 (got $status)"
[[ ! -e "$repo_root/tmp-forbidden-sandbox" ]] || fail "forbidden repo subdir must not be created"

status=0
bash "$prepare" --out-dir "$repo_root" --skill "$skill_a" >/dev/null 2>&1 || status=$?
[[ "$status" -eq 2 ]] || fail "--out-dir equal to repo root must fail with exit 2 (got $status)"

ag_log="$tmp_dir/antigravity.jsonl"
cat >"$ag_log" <<'EOF'
{"step_index":0,"type":"USER_INPUT","status":"DONE","content":"Fix the script."}
{"step_index":1,"type":"PLANNER_RESPONSE","status":"DONE","tool_calls":[{"name":"read_file","args":{"Path":"\"/tmp/ws/.agents/skills/alpha-skill/SKILL.md\""}},{"name":"read_file","args":{"Path":"\"/tmp/ws/README.md\""}},{"name":"read_file","args":{"Path":"\"/tmp/ws/README.md\""}}]}
{"step_index":2,"type":"PLANNER_RESPONSE","status":"DONE","tool_calls":[{"name":"run_command","args":{"CommandLine":"\"bash scripts/check.sh\""}}]}
{"step_index":3,"type":"GENERIC","status":"DONE","content":"Command exited with code 1.\nboom"}
EOF
ag_out="$("$inspect" --transcript "$ag_log" --skill alpha-skill)"
expect_contains "ag harness" "$ag_out" "harness: antigravity"
expect_contains "ag turns" "$ag_out" "turns: 2"
expect_contains "ag skill read" "$ag_out" "skill_read (alpha-skill): yes (/tmp/ws/.agents/skills/alpha-skill/SKILL.md)"
expect_contains "ag dedup count" "$ag_out" "files_read (2):"
expect_contains "ag cmd" "$ag_out" "bash scripts/check.sh"
expect_contains "ag error" "$ag_out" "tool_errors (1):"
expect_contains "ag exit code" "$ag_out" "code 1"

cc_log="$tmp_dir/claude.jsonl"
cat >"$cc_log" <<'EOF'
{"type":"assistant","message":{"role":"assistant","content":[{"type":"tool_use","id":"t1","name":"Read","input":{"file_path":"/tmp/ws/.agents/skills/alpha-skill/SKILL.md"}},{"type":"tool_use","id":"t2","name":"Bash","input":{"command":"pytest -q"}}]}}
{"type":"user","message":{"role":"user","content":[{"type":"tool_result","tool_use_id":"t2","is_error":true,"content":"1 failed"}]}}
EOF
cc_out="$("$inspect" --transcript "$cc_log" --skill alpha-skill)"
expect_contains "cc harness" "$cc_out" "harness: claude-code"
expect_contains "cc skill read" "$cc_out" "skill_read (alpha-skill): yes"
expect_contains "cc cmd" "$cc_out" "pytest -q"
expect_contains "cc error" "$cc_out" "Bash: 1 failed"

codex_log="$tmp_dir/codex.jsonl"
cat >"$codex_log" <<'EOF'
{"type":"session_meta","payload":{"id":"s1"}}
{"type":"response_item","payload":{"type":"function_call","call_id":"c1","name":"shell_command","arguments":"{\"command\":[\"bash\",\"-lc\",\"sed -n '1,80p' .agents/skills/alpha-skill/SKILL.md && git status --short\"]}"}}
{"type":"response_item","payload":{"type":"function_call_output","call_id":"c1","output":"{\"output\":\"ok\",\"metadata\":{\"exit_code\":0}}"}}
{"type":"response_item","payload":{"type":"custom_tool_call","call_id":"c2","name":"exec","input":"text(await tools.exec_command({cmd:\"bash scripts/run.sh\"}))"}}
{"type":"response_item","payload":{"type":"custom_tool_call_output","call_id":"c2","output":[{"type":"input_text","text":"Process exited with code 2\nfailed"}]}}
{"type":"response_item","payload":{"type":"message","role":"assistant","content":[{"type":"output_text","text":"Done"}]}}
EOF
codex_out="$("$inspect" --transcript "$codex_log" --skill alpha-skill)"
expect_contains "codex harness" "$codex_out" "harness: codex"
expect_contains "codex skill read via sed" "$codex_out" "skill_read (alpha-skill): yes (.agents/skills/alpha-skill/SKILL.md)"
expect_contains "codex exec cmd" "$codex_out" "bash scripts/run.sh"
expect_contains "codex error" "$codex_out" "exec: exited with code 2"

pi_log="$tmp_dir/pi.jsonl"
cat >"$pi_log" <<'EOF'
{"type":"session","version":3,"cwd":"/tmp/ws"}
{"type":"message","message":{"role":"assistant","content":[{"type":"toolCall","id":"p1","name":"read","arguments":{"path":"/tmp/ws/src/app.py"}},{"type":"toolCall","id":"p2","name":"bash","arguments":{"command":"ls .agents/skills/alpha-skill && echo .agents/skills/alpha-skill/SKILL.md"}}]}}
{"type":"message","message":{"role":"toolResult","toolCallId":"p2","toolName":"bash","content":[{"type":"text","text":"permission denied"}],"isError":true}}
EOF
pi_out="$("$inspect" --transcript "$pi_log" --skill alpha-skill)"
expect_contains "pi harness" "$pi_out" "harness: pi"
expect_contains "pi missing skill read" "$pi_out" "skill_read (alpha-skill): no"
expect_contains "pi read app.py" "$pi_out" "/tmp/ws/src/app.py"
expect_contains "pi cmd" "$pi_out" "ls .agents/skills/alpha-skill"
expect_contains "pi error" "$pi_out" "bash: permission denied"

printf '[PASS] eval-skill prepare-eval.sh and inspect-transcript.py\n'
