#!/usr/bin/env bash
set -euo pipefail

script="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/issue-status.sh"
tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT

fail() {
  printf '[FAIL] %s\n' "$*" >&2
  exit 1
}

export FAKE_GH="$tmp_dir/gh"
mkdir -p "$FAKE_GH" "$tmp_dir/bin"

cat >"$tmp_dir/bin/gh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
case "$1 $2" in
  "repo view")
    echo "acme/demo"
    ;;
  "issue view")
    issue="$3"
    repo=""
    shift 3
    while (($#)); do
      case "$1" in
        -R) repo="$2"; shift 2 ;;
        *) shift ;;
      esac
    done
    file="$FAKE_GH/${repo//\//_}-issue-${issue}.json"
    [[ -f "$file" ]] || { echo "issue not found: $file" >&2; exit 1; }
    cat "$file"
    ;;
  "pr list")
    repo=""
    head=""
    shift 2
    while (($#)); do
      case "$1" in
        -R) repo="$2"; shift 2 ;;
        --head) head="$2"; shift 2 ;;
        *) shift ;;
      esac
    done
    file="$FAKE_GH/${repo//\//_}-prlist-${head}.json"
    if [[ -f "$file" ]]; then
      cat "$file"
    else
      echo "[]"
    fi
    ;;
  "pr view")
    pr="$3"
    repo=""
    shift 3
    while (($#)); do
      case "$1" in
        -R) repo="$2"; shift 2 ;;
        *) shift ;;
      esac
    done
    file="$FAKE_GH/${repo//\//_}-pr-${pr}.json"
    [[ -f "$file" ]] || { echo "pr not found: $file" >&2; exit 1; }
    cat "$file"
    ;;
  *)
    echo "unsupported fake gh invocation: $*" >&2
    exit 1
    ;;
esac
EOF
chmod +x "$tmp_dir/bin/gh"
export PATH="$tmp_dir/bin:$PATH"

write_fixture() {
  local name="$1"
  cat >"$FAKE_GH/$name"
}

run_case() {
  local label="$1"
  shift
  bash "$script" "$@" >"$tmp_dir/out" 2>"$tmp_dir/err" ||
    fail "$label: script failed: $(cat "$tmp_dir/err")"
}

expect_kv() {
  local label="$1" kv="$2"
  grep -qxF -- "$kv" "$tmp_dir/out" ||
    fail "$label: expected '$kv', got:\n$(cat "$tmp_dir/out")"
}

sha1="1111111111111111111111111111111111111111"
sha2="2222222222222222222222222222222222222222"
pid1="aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"

write_fixture "acme_demo-issue-1.json" <<'EOF'
{"number":1,"state":"OPEN","body":"Please fix the crash on startup.","comments":[]}
EOF
run_case "raw unready issue" 1
expect_kv "raw unready issue" "confirmation=unconfirmed"
expect_kv "raw unready issue" "next_role=coordinator"

write_fixture "acme_demo-issue-2.json" <<'EOF'
{
  "number": 2,
  "state": "OPEN",
  "body": "## Background\r\n\r\nBug details.\r\n\r\n## Task: Fix startup\r\n\r\n**Change**\r\n- [ ] Fix\r\n",
  "comments": [
    {"createdAt": "2026-12-01T01:00:00Z", "isMinimized": false, "body": "> [CONFIRMED]\nDo not trigger on quotes."},
    {"createdAt": "2026-12-01T01:05:00Z", "isMinimized": true, "body": "[CONFIRMED]\nHidden old comment."}
  ]
}
EOF
run_case "ready unconfirmed issue" 2
expect_kv "ready unconfirmed issue" "confirmation=unconfirmed"
expect_kv "ready unconfirmed issue" "stop_the_line=none"
expect_kv "ready unconfirmed issue" "next_role=human-confirm"

write_fixture "acme_demo-issue-3.json" <<'EOF'
{
  "number": 3,
  "state": "OPEN",
  "body": "## Task: Add feature",
  "comments": [
    {"createdAt": "2026-12-01T02:00:00Z", "isMinimized": false, "body": "\r\n[CONFIRMED] 2026-12-01\r\nGo ahead."}
  ]
}
EOF
run_case "confirmed no PR" 3
expect_kv "confirmed no PR" "confirmation=confirmed"
expect_kv "confirmed no PR" "pr_number=none"
expect_kv "confirmed no PR" "next_role=owner"

write_fixture "acme_demo-prlist-issue-3.json" <<'EOF'
[
  {"number": 30, "state": "CLOSED", "updatedAt": "2026-12-01T02:10:00Z"},
  {"number": 31, "state": "OPEN", "updatedAt": "2026-12-01T02:20:00Z"}
]
EOF
write_fixture "acme_demo-pr-31.json" <<EOF
{
  "number": 31,
  "state": "OPEN",
  "isDraft": true,
  "headRefOid": "$sha1",
  "statusCheckRollup": [],
  "comments": [],
  "reviews": []
}
EOF
run_case "draft PR" 3
expect_kv "draft PR" "pr_number=31"
expect_kv "draft PR" "pr_draft=true"
expect_kv "draft PR" "next_role=owner"

write_fixture "acme_demo-pr-31.json" <<EOF
{
  "number": 31,
  "state": "OPEN",
  "isDraft": false,
  "headRefOid": "$sha1",
  "statusCheckRollup": [
    {"__typename": "CheckRun", "status": "COMPLETED", "conclusion": "SUCCESS"},
    {"__typename": "CheckRun", "status": "IN_PROGRESS", "conclusion": null}
  ],
  "comments": [],
  "reviews": []
}
EOF
run_case "ready PR CI pending" 3
expect_kv "ready PR CI pending" "ci=pending"
expect_kv "ready PR CI pending" "next_role=owner"

write_fixture "acme_demo-pr-31.json" <<EOF
{
  "number": 31,
  "state": "OPEN",
  "isDraft": false,
  "headRefOid": "$sha1",
  "statusCheckRollup": [
    {"__typename": "StatusContext", "state": "FAILURE"}
  ],
  "comments": [],
  "reviews": []
}
EOF
run_case "ready PR CI fail StatusContext" 3
expect_kv "ready PR CI fail StatusContext" "ci=fail"
expect_kv "ready PR CI fail StatusContext" "next_role=owner"

write_fixture "acme_demo-pr-31.json" <<EOF
{
  "number": 31,
  "state": "OPEN",
  "isDraft": false,
  "headRefOid": "$sha1",
  "statusCheckRollup": [
    {"__typename": "CheckRun", "status": "COMPLETED", "conclusion": "SUCCESS"},
    {"__typename": "CheckRun", "status": "COMPLETED", "conclusion": "SKIPPED"}
  ],
  "comments": [],
  "reviews": []
}
EOF
run_case "ready PR CI pass awaiting verifier" 3
expect_kv "ready PR CI pass awaiting verifier" "ci=pass"
expect_kv "ready PR CI pass awaiting verifier" "verdict=none"
expect_kv "ready PR CI pass awaiting verifier" "next_role=verifier"

write_fixture "acme_demo-pr-31.json" <<EOF
{
  "number": 31,
  "state": "OPEN",
  "isDraft": false,
  "headRefOid": "$sha1",
  "statusCheckRollup": [
    {"__typename": "CheckRun", "status": "COMPLETED", "conclusion": "SUCCESS"}
  ],
  "comments": [
    {
      "createdAt": "2026-12-01T03:00:00Z",
      "isMinimized": false,
      "body": "[VERDICT: FAIL]\r\n- head_sha: \`$sha1\`\r\n- patch_id: \`$pid1\`\r\n\r\nBlocking bug found."
    }
  ],
  "reviews": []
}
EOF
run_case "verdict FAIL on head" 3
expect_kv "verdict FAIL on head" "verdict=FAIL"
expect_kv "verdict FAIL on head" "verdict_matches_head=yes"
expect_kv "verdict FAIL on head" "next_role=owner"

write_fixture "acme_demo-pr-31.json" <<EOF
{
  "number": 31,
  "state": "OPEN",
  "isDraft": false,
  "headRefOid": "$sha2",
  "statusCheckRollup": [
    {"__typename": "CheckRun", "status": "COMPLETED", "conclusion": "SUCCESS"}
  ],
  "comments": [
    {
      "createdAt": "2026-12-01T03:00:00Z",
      "isMinimized": false,
      "body": "[VERDICT: FAIL]\n- head_sha: \`$sha1\`\n- patch_id: \`$pid1\`"
    }
  ],
  "reviews": []
}
EOF
run_case "owner pushed newer head after FAIL" 3
expect_kv "owner pushed newer head after FAIL" "verdict=FAIL"
expect_kv "owner pushed newer head after FAIL" "verdict_matches_head=no"
expect_kv "owner pushed newer head after FAIL" "next_role=verifier"

write_fixture "acme_demo-pr-31.json" <<EOF
{
  "number": 31,
  "state": "OPEN",
  "isDraft": false,
  "headRefOid": "$sha2",
  "statusCheckRollup": [
    {"__typename": "CheckRun", "status": "COMPLETED", "conclusion": "SUCCESS"}
  ],
  "comments": [
    {
      "createdAt": "2026-12-01T03:00:00Z",
      "isMinimized": false,
      "body": "[VERDICT: FAIL]\n- head_sha: \`$sha1\`\n- patch_id: \`$pid1\`"
    },
    {
      "createdAt": "2026-12-01T04:00:00Z",
      "isMinimized": false,
      "body": "[VERDICT: PASS]\n- head_sha: \`$sha2\`\n- patch_id: \`$pid1\`"
    }
  ],
  "reviews": []
}
EOF
run_case "verdict PASS on current head" 3
expect_kv "verdict PASS on current head" "verdict=PASS"
expect_kv "verdict PASS on current head" "verdict_sha=$sha2"
expect_kv "verdict PASS on current head" "verdict_patch_id=$pid1"
expect_kv "verdict PASS on current head" "verdict_matches_head=yes"
expect_kv "verdict PASS on current head" "next_role=human-merge"

write_fixture "acme_demo-pr-31.json" <<EOF
{
  "number": 31,
  "state": "OPEN",
  "isDraft": false,
  "headRefOid": "$sha2",
  "statusCheckRollup": [],
  "comments": [],
  "reviews": [
    {
      "submittedAt": "2026-12-01T04:30:00Z",
      "state": "COMMENTED",
      "body": "[VERDICT: PASS+NOTES]\n- head_sha: \`${sha2:0:12}\`\n- patch_id: \`$pid1\`"
    }
  ]
}
EOF
run_case "verdict PASS+NOTES in review with no CI checks" 3
expect_kv "verdict PASS+NOTES in review with no CI checks" "ci=none"
expect_kv "verdict PASS+NOTES in review with no CI checks" "verdict=PASS+NOTES"
expect_kv "verdict PASS+NOTES in review with no CI checks" "verdict_matches_head=yes"
expect_kv "verdict PASS+NOTES in review with no CI checks" "next_role=human-merge"

write_fixture "acme_demo-pr-31.json" <<EOF
{
  "number": 31,
  "state": "OPEN",
  "isDraft": false,
  "headRefOid": "$sha2",
  "statusCheckRollup": [],
  "comments": [
    {
      "createdAt": "2026-12-01T04:00:00Z",
      "isMinimized": false,
      "body": "[VERDICT: PASS]\n- head_sha: \`$sha1\`\n- patch_id: \`$pid1\`"
    }
  ],
  "reviews": []
}
EOF
run_case "stale PASS after rebase" 3
expect_kv "stale PASS after rebase" "verdict=PASS"
expect_kv "stale PASS after rebase" "verdict_matches_head=no"
expect_kv "stale PASS after rebase" "next_role=verifier"

write_fixture "acme_demo-issue-3.json" <<'EOF'
{
  "number": 3,
  "state": "OPEN",
  "body": "## Task: Add feature",
  "comments": [
    {"createdAt": "2026-12-01T02:00:00Z", "isMinimized": false, "body": "[CONFIRMED]"},
    {"createdAt": "2026-12-01T05:00:00Z", "isMinimized": false, "body": "[STOP-THE-LINE]\nAPI assumption is false."}
  ]
}
EOF
run_case "open stop-the-line overrides PR" 3
expect_kv "open stop-the-line overrides PR" "confirmation=stop-the-line"
expect_kv "open stop-the-line overrides PR" "stop_the_line=open"
expect_kv "open stop-the-line overrides PR" "next_role=coordinator"

write_fixture "acme_demo-issue-3.json" <<'EOF'
{
  "number": 3,
  "state": "OPEN",
  "body": "## Task: Add feature (revised)",
  "comments": [
    {"createdAt": "2026-12-01T02:00:00Z", "isMinimized": false, "body": "[CONFIRMED]"},
    {"createdAt": "2026-12-01T05:00:00Z", "isMinimized": false, "body": "[STOP-THE-LINE]\nAPI assumption is false."},
    {"createdAt": "2026-12-01T05:30:00Z", "isMinimized": false, "body": "[READY-FOR-CONFIRM]\nUpdated issue body."}
  ]
}
EOF
run_case "stop-the-line revised awaiting human reconfirm" 3
expect_kv "stop-the-line revised awaiting human reconfirm" "confirmation=unconfirmed"
expect_kv "stop-the-line revised awaiting human reconfirm" "stop_the_line=none"
expect_kv "stop-the-line revised awaiting human reconfirm" "next_role=human-confirm"

write_fixture "acme_demo-issue-3.json" <<'EOF'
{
  "number": 3,
  "state": "OPEN",
  "body": "## Task: Add feature (revised)",
  "comments": [
    {"createdAt": "2026-12-01T02:00:00Z", "isMinimized": false, "body": "[CONFIRMED]"},
    {"createdAt": "2026-12-01T05:00:00Z", "isMinimized": false, "body": "[STOP-THE-LINE]"},
    {"createdAt": "2026-12-01T06:00:00Z", "isMinimized": false, "body": "[CONFIRMED] Reconfirmed."}
  ]
}
EOF
run_case "reconfirmed after stop-the-line" 3
expect_kv "reconfirmed after stop-the-line" "confirmation=confirmed"
expect_kv "reconfirmed after stop-the-line" "stop_the_line=none"
expect_kv "reconfirmed after stop-the-line" "next_role=verifier"

write_fixture "other_repo-issue-9.json" <<'EOF'
{"number":9,"state":"OPEN","body":"## Task: Ship","comments":[{"createdAt":"2026-12-01T01:00:00Z","isMinimized":false,"body":"[CONFIRMED]"}]}
EOF
write_fixture "other_repo-pr-99.json" <<EOF
{"number":99,"state":"MERGED","isDraft":false,"headRefOid":"$sha1","statusCheckRollup":[],"comments":[],"reviews":[]}
EOF
run_case "explicit repo and pr merged" 9 --repo other/repo --pr 99
expect_kv "explicit repo and pr merged" "repo=other/repo"
expect_kv "explicit repo and pr merged" "pr_state=MERGED"
expect_kv "explicit repo and pr merged" "next_role=done"

write_fixture "acme_demo-issue-4.json" <<'EOF'
{"number":4,"state":"CLOSED","body":"Done.","comments":[]}
EOF
run_case "closed issue" 4
expect_kv "closed issue" "issue_state=CLOSED"
expect_kv "closed issue" "next_role=done"

if bash "$script" abc >/dev/null 2>"$tmp_dir/err"; then
  fail "non-numeric issue should fail"
fi
grep -q "issue number is required" "$tmp_dir/err" || fail "unexpected error for non-numeric issue"

bash "$script" --help >"$tmp_dir/help" 2>"$tmp_dir/err" ||
  fail "--help exited non-zero: $(cat "$tmp_dir/err")"
grep -q -- "--template" "$tmp_dir/help" || fail "--help missing --template"
grep -q -- "next_role" "$tmp_dir/help" || fail "--help missing output fields"

template_file="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/assets/issue.template.md"
bash "$script" --template >"$tmp_dir/tpl1" 2>"$tmp_dir/err" ||
  fail "--template failed: $(cat "$tmp_dir/err")"
bash "$script" --template >"$tmp_dir/tpl2" 2>"$tmp_dir/err" ||
  fail "--template second run failed: $(cat "$tmp_dir/err")"
diff -u "$template_file" "$tmp_dir/tpl1" || fail "--template output differs from assets/issue.template.md"
diff -u "$tmp_dir/tpl1" "$tmp_dir/tpl2" || fail "--template output not idempotent"

if bash "$script" --template 1 >/dev/null 2>"$tmp_dir/err"; then
  fail "--template with issue number should fail"
fi
grep -q "cannot be combined" "$tmp_dir/err" || fail "unexpected error for --template with extra arg"

verdict_tpl="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../verify-pr/assets" && pwd)/verdict.template.md"
check_verdict="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../verify-pr/scripts" && pwd)/check-verdict.sh"
[[ -f "$verdict_tpl" ]] || fail "missing verify-pr verdict template: $verdict_tpl"

compact_verdict_json() {
  local verdict="$1" sha="$2" pid="$3" gates_line="$4" exec_line="$5" finding_line="$6"
  python3 - "$verdict_tpl" "$check_verdict" "$verdict" "$sha" "$pid" "$gates_line" "$exec_line" "$finding_line" <<'PY'
import json, subprocess, sys, tempfile
tpl_path, checker, verdict, sha, pid, gates_line, exec_line, finding_line = sys.argv[1:9]
body = open(tpl_path, encoding="utf-8").read()
replacements = {
    "[VERDICT: PASS|PASS+NOTES|FAIL]": f"[VERDICT: {verdict}]",
    "<40-char-head-sha>": sha,
    "<40-char-stable-patch-id>": pid,
    "- rebase_of: `<prior-verified-head-sha>` (delete unless rebase carry-forward)\n": "",
    "<PASS | static/tests FAIL (<reason>) | runtime BLOCKED (<reason>)>": gates_line,
    "<independent | rebase-carry-forward | not-applicable (<reason>) | blocked (<reason>)>": exec_line,
    "<high-level scenario count, coverage categories, and key metrics only; or N/A — <reason>>": "3 scenarios across 2 seeds (6/6 passed, zero leaked processes).",
    "<untested scenarios, environments, or edge cases; or None.>": "None.",
    "<inline rendered images, plots, or videos; or N/A — <reason>>": "N/A — pure CLI text output.",
    "- `None.` (for `PASS`; delete the lines below when passing)\n- Blocking (`FAIL` only): `<path:line>` — <wrong behavior, failing check, boundary leak, or mismatch with PR summary>\n- Non-blocking (`PASS+NOTES`): `<path:line>` — <note> (follow-up: `#<issue>`)": finding_line,
    "<Ready to merge | Specific decision or additional runtime scenario needed from human>": "Ready to merge.",
}
for old, new in replacements.items():
    assert old in body, f"missing template anchor: {old!r}"
    body = body.replace(old, new)
with tempfile.NamedTemporaryFile("w", encoding="utf-8", suffix=".md") as tf:
    tf.write(body)
    tf.flush()
    res = subprocess.run(["bash", checker, tf.name], capture_output=True, text=True)
    assert res.returncode == 0, f"check-verdict failed for {verdict}: {res.stderr}"
print(json.dumps(body))
PY
}

write_fixture "acme_demo-issue-5.json" <<'EOF'
{
  "number": 5,
  "state": "OPEN",
  "body": "## Task: Compact verdict regression",
  "comments": [
    {"createdAt": "2026-12-01T01:00:00Z", "isMinimized": false, "body": "[CONFIRMED]"}
  ]
}
EOF
write_fixture "acme_demo-prlist-issue-5.json" <<'EOF'
[{"number": 50, "state": "OPEN", "updatedAt": "2026-12-01T02:00:00Z"}]
EOF

compact_fail_body="$(compact_verdict_json "FAIL" "$sha1" "$pid1" "static/tests PASS, runtime BLOCKED (GPU unavailable)" "blocked (GPU host unavailable)" "- Blocking (\`FAIL\` only): \`src/run.py:10\` — live runtime check blocked.")"
write_fixture "acme_demo-pr-50.json" <<EOF
{
  "number": 50,
  "state": "OPEN",
  "isDraft": false,
  "headRefOid": "$sha1",
  "statusCheckRollup": [{"__typename": "CheckRun", "status": "COMPLETED", "conclusion": "SUCCESS"}],
  "comments": [{"createdAt": "2026-12-01T03:00:00Z", "isMinimized": false, "body": $compact_fail_body}],
  "reviews": []
}
EOF
run_case "compact verdict template FAIL" 5
expect_kv "compact verdict template FAIL" "verdict=FAIL"
expect_kv "compact verdict template FAIL" "verdict_sha=$sha1"
expect_kv "compact verdict template FAIL" "verdict_patch_id=$pid1"
expect_kv "compact verdict template FAIL" "verdict_matches_head=yes"
expect_kv "compact verdict template FAIL" "next_role=owner"

compact_pass_notes_body="$(compact_verdict_json "PASS+NOTES" "$sha2" "$pid1" "PASS" "independent" "- Non-blocking (\`PASS+NOTES\`): \`src/run.py:22\` — optional flag (follow-up: \`#88\`)")"
write_fixture "acme_demo-pr-50.json" <<EOF
{
  "number": 50,
  "state": "OPEN",
  "isDraft": false,
  "headRefOid": "$sha2",
  "statusCheckRollup": [{"__typename": "CheckRun", "status": "COMPLETED", "conclusion": "SUCCESS"}],
  "comments": [{"createdAt": "2026-12-01T04:00:00Z", "isMinimized": false, "body": $compact_pass_notes_body}],
  "reviews": []
}
EOF
run_case "compact verdict template PASS+NOTES" 5
expect_kv "compact verdict template PASS+NOTES" "verdict=PASS+NOTES"
expect_kv "compact verdict template PASS+NOTES" "verdict_sha=$sha2"
expect_kv "compact verdict template PASS+NOTES" "verdict_patch_id=$pid1"
expect_kv "compact verdict template PASS+NOTES" "verdict_matches_head=yes"
expect_kv "compact verdict template PASS+NOTES" "next_role=human-merge"

compact_pass_body="$(compact_verdict_json "PASS" "$sha2" "$pid1" "PASS" "independent" "- \`None.\`")"
write_fixture "acme_demo-pr-50.json" <<EOF
{
  "number": 50,
  "state": "OPEN",
  "isDraft": false,
  "headRefOid": "$sha2",
  "statusCheckRollup": [{"__typename": "CheckRun", "status": "COMPLETED", "conclusion": "SUCCESS"}],
  "comments": [{"createdAt": "2026-12-01T05:00:00Z", "isMinimized": false, "body": $compact_pass_body}],
  "reviews": []
}
EOF
run_case "compact verdict template PASS" 5
expect_kv "compact verdict template PASS" "verdict=PASS"
expect_kv "compact verdict template PASS" "verdict_sha=$sha2"
expect_kv "compact verdict template PASS" "verdict_patch_id=$pid1"
expect_kv "compact verdict template PASS" "verdict_matches_head=yes"
expect_kv "compact verdict template PASS" "next_role=human-merge"

write_fixture "acme_demo-issue-6.json" <<'EOF'
{"number":6,"title":"[RFC] Unified simulation boundary","state":"OPEN","body":"## Goal\nDesign discussion.","comments":[]}
EOF
if bash "$script" 6 >/dev/null 2>"$tmp_dir/err"; then
  fail "[RFC] issue should fail in issue-status.sh"
fi
grep -q "belong to /design-rfc" "$tmp_dir/err" || fail "unexpected error for [RFC] issue: $(cat "$tmp_dir/err")"

write_fixture "acme_demo-issue-7.json" <<'EOF'
{"number":7,"title":"[rfc / Roadmap] Q3 architecture","state":"OPEN","body":"## Goal\nRoadmap.","comments":[]}
EOF
if bash "$script" 7 >/dev/null 2>"$tmp_dir/err"; then
  fail "[RFC / Roadmap] issue should fail in issue-status.sh"
fi
grep -q "belong to /design-rfc" "$tmp_dir/err" || fail "unexpected error for [RFC / Roadmap] issue: $(cat "$tmp_dir/err")"

write_fixture "acme_demo-issue-8.json" <<'EOF'
{"number":8,"title":"feat(design-rfc): enforce [RFC] title prefix","state":"OPEN","body":"## Task: Ship","comments":[]}
EOF
run_case "implementation issue mentioning [RFC] mid-title" 8
expect_kv "implementation issue mentioning [RFC] mid-title" "next_role=human-confirm"


write_fixture "acme_demo-issue-90.json" <<'JSON'
{
  "number": 90,
  "state": "OPEN",
  "body": "## Goal\n[CONFIRMED] written inside body by mistake.\n\n## Task: Fix parser\n- [ ] Fix",
  "comments": []
}
JSON
run_case "confirmed mistakenly in body" 90
expect_kv "confirmed mistakenly in body" "confirmation=unconfirmed"
expect_kv "confirmed mistakenly in body" "body_marker_warning=confirmed-in-body"
expect_kv "confirmed mistakenly in body" "verdict_format_warning=none"
expect_kv "confirmed mistakenly in body" "next_role=human-confirm"

write_fixture "acme_demo-issue-91.json" <<'JSON'
{
  "number": 91,
  "state": "OPEN",
  "body": "## Task: Fix parser\n- [ ] Fix",
  "comments": [
    {"createdAt": "2026-12-01T01:00:00Z", "isMinimized": false, "body": "[CONFIRMED] 2026-12-01"}
  ]
}
JSON
write_fixture "acme_demo-prlist-issue-91.json" <<'JSON'
[
  {"number": 92, "state": "OPEN", "updatedAt": "2026-12-01T02:00:00Z"}
]
JSON
write_fixture "acme_demo-pr-92.json" <<JSON
{
  "number": 92,
  "state": "OPEN",
  "isDraft": false,
  "headRefOid": "$sha1",
  "statusCheckRollup": [
    {"__typename": "CheckRun", "status": "COMPLETED", "conclusion": "SUCCESS"}
  ],
  "comments": [
    {
      "createdAt": "2026-12-01T03:00:00Z",
      "isMinimized": false,
      "body": "### Independent Verdict: [VERDICT: PASS]\n- head_sha: \`$sha1\`"
    }
  ],
  "reviews": []
}
JSON
run_case "wrapped verdict heading" 91
expect_kv "wrapped verdict heading" "confirmation=confirmed"
expect_kv "wrapped verdict heading" "body_marker_warning=none"
expect_kv "wrapped verdict heading" "verdict=none"
expect_kv "wrapped verdict heading" "verdict_format_warning=malformed-verdict-comment"
expect_kv "wrapped verdict heading" "next_role=verifier"

write_fixture "acme_demo-pr-92.json" <<JSON
{
  "number": 92,
  "state": "OPEN",
  "isDraft": false,
  "headRefOid": "$sha1",
  "statusCheckRollup": [
    {"__typename": "CheckRun", "status": "COMPLETED", "conclusion": "SUCCESS"}
  ],
  "comments": [
    {
      "createdAt": "2026-12-01T03:00:00Z",
      "isMinimized": false,
      "body": "### Verification Result: \`PASS+NOTES\` (HEAD \`1111111\`)\nAll tests green."
    }
  ],
  "reviews": []
}
JSON
run_case "free-form heading verdict" 91
expect_kv "free-form heading verdict" "verdict=none"
expect_kv "free-form heading verdict" "verdict_format_warning=malformed-verdict-comment"
expect_kv "free-form heading verdict" "next_role=verifier"

echo "[OK] issue-status.sh"
