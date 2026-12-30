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
  "api graphql")
    cat >/dev/null
    shift 2
    for arg in "$@"; do
      case "$arg" in
        owner=*) owner="${arg#owner=}" ;;
        name=*) name="${arg#name=}" ;;
        issue=*) issue="${arg#issue=}" ;;
        legacy=*) legacy="${arg#legacy=}" ;;
      esac
    done
    prefix="$FAKE_GH/${owner}_${name}"
    linked="$prefix-linked-$issue.json"
    previous="$prefix-prlist-$legacy.json"
    [[ -f "$linked" ]] || linked=/dev/null
    [[ -f "$previous" ]] || previous=/dev/null
    jq -n --slurpfile linked "$linked" --slurpfile previous "$previous" '
      {data:{repository:{issue:{closedByPullRequestsReferences:{nodes:($linked[0] // [])}}, legacy:{nodes:($previous[0] // [])}}}}'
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
run_case "plain open issue" 1
expect_kv "plain open issue" "next_role=owner"
expect_kv "plain open issue" "stop_the_line=none"
if grep -q '^confirmation=' "$tmp_dir/out"; then fail 'retired confirmation gate'; fi

write_fixture "acme_demo-linked-1.json" <<'EOF'
[
  {"number":42,"state":"OPEN","repository":{"nameWithOwner":"Acme/Demo"}},
  {"number":87,"state":"OPEN","repository":{"nameWithOwner":"other/demo"}},
  {"number":43,"state":"CLOSED","repository":{"nameWithOwner":"acme/demo"}}
]
EOF
write_fixture "acme_demo-prlist-issue-1.json" <<'EOF'
[{"number":89,"state":"OPEN","updatedAt":"2026-12-01T02:20:00Z"}]
EOF
write_fixture "acme_demo-pr-42.json" <<EOF
{"number":42,"state":"OPEN","headRefName":"fix-archive-cleanup-1","headRefOid":"$sha1","isDraft":false}
EOF
run_case "linked feature branch" 1
expect_kv "linked feature branch" "pr_number=42"
expect_kv "linked feature branch" "next_role=verifier"

write_fixture "acme_demo-pr-89.json" <<EOF
{"number":89,"state":"OPEN","headRefName":"issue-1","headRefOid":"$sha2","isDraft":false}
EOF
for state in CLOSED MERGED; do
  write_fixture "acme_demo-linked-1.json" <<EOF
[{"number":42,"state":"$state","repository":{"nameWithOwner":"acme/demo"}}]
EOF
  run_case "active legacy vs $state link" 1
  expect_kv "active legacy vs $state link" "pr_number=89"
  expect_kv "active legacy vs $state link" "next_role=verifier"
done

write_fixture "acme_demo-issue-10.json" <<'EOF'
{"number":10,"comments":[]}
EOF
if bash "$script" 10 >/dev/null 2>"$tmp_dir/err"; then fail 'missing Issue state'; fi
grep -q 'missing or invalid issue state' "$tmp_dir/err" || fail 'missing state diagnostic'

write_fixture "acme_demo-issue-11.json" <<'EOF'
{"number":11,"state":"OPEN","comments":[{"body":"[READY-FOR-CONFIRM]"}]}
EOF
run_case "legacy draft needs no approval" 11
expect_kv "legacy draft needs no approval" "next_role=owner"

write_fixture "acme_demo-issue-2.json" <<'EOF'
{
  "number": 2,
  "state": "OPEN",
  "body": "## Background\r\n\r\nBug details.\r\n\r\n## Task: Fix startup\r\n\r\n**Change**\r\n- [ ] Fix\r\n",
  "comments": [
    {"createdAt": "2026-12-01T01:00:00Z", "isMinimized": false, "body": "> [STOP-THE-LINE]\nDo not trigger on quotes."},
    {"createdAt": "2026-12-01T01:05:00Z", "isMinimized": true, "body": "[STOP-THE-LINE]\nHidden old comment."}
  ]
}
EOF
run_case "hidden and quoted stops" 2
expect_kv "hidden and quoted stops" "stop_the_line=none"
expect_kv "hidden and quoted stops" "next_role=owner"

write_fixture "acme_demo-issue-3.json" <<'EOF'
{
  "number": 3,
  "state": "OPEN",
  "body": "## Task: Add feature",
  "comments": []
}
EOF
run_case "no comments or PR" 3
expect_kv "no comments or PR" "pr_number=none"
expect_kv "no comments or PR" "next_role=owner"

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
run_case "unresolved stop survives draft" 3
expect_kv "unresolved stop survives draft" "stop_the_line=open"
expect_kv "unresolved stop survives draft" "next_role=coordinator"

write_fixture "acme_demo-issue-3.json" <<'EOF'
{
  "number": 3,
  "state": "OPEN",
  "body": "## Task: Add feature (revised)",
  "comments": [
    {"createdAt": "2026-12-01T02:00:00Z", "isMinimized": false, "body": "[CONFIRMED]"},
    {"createdAt": "2026-12-01T05:00:00Z", "isMinimized": false, "body": "[STOP-THE-LINE]"},
    {"createdAt": "2026-12-01T06:00:00Z", "isMinimized": false, "body": "[RESOLVED] Fixed API."}
  ]
}
EOF
run_case "resolved blocker" 3
expect_kv "resolved blocker" "stop_the_line=none"
expect_kv "resolved blocker" "next_role=verifier"

write_fixture "acme_demo-issue-12.json" <<'EOF'
{"number":12,"state":"OPEN","comments":[{"body":"[STOP-THE-LINE]\nOld blocker"},{"body":"[CONFIRMED] Resolved under previous workflow"}]}
EOF
run_case "legacy resolution" 12
expect_kv "legacy resolution" "stop_the_line=none"
expect_kv "legacy resolution" "next_role=owner"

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
    "<untested realistic scenarios or environments; or None.>": "None.",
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
expect_kv "implementation issue mentioning [RFC] mid-title" "next_role=owner"


issue_ok="$tmp_dir/issue-ok.md"
cat >"$issue_ok" <<'EOF'
## Goal

- **Bug**: `executor.py` reads `JOB_MAX_RETRIES` directly, ignoring explicit `--retries 2`.

## Boundaries

```mermaid
flowchart LR
  A["cli.py"] --> B["retry_policy.py"] --> C["executor.py (pure)"]
```

- Preserve: existing `--retries` flag and default 3 retries.
- Out of scope: Redis cluster tuning.

## Verification

- 设 `JOB_MAX_RETRIES=99` 并传 `--retries 2`，持续失败任务仅重试 2 次。

## Task: Extract retry policy

- [ ] Move policy object to `retry_policy.py` and pass it from `cli.py`.
EOF
bash "$script" --check "$issue_ok" >/dev/null || fail "valid issue draft should pass --check"

issue_bad="$tmp_dir/issue-bad.md"
cat >"$issue_bad" <<'EOF'
## Goal
- **Bug**: 这是一段刻意超过八十个字符上限的超长问题背景描述，故意把所有历史细节、内部实现、堆栈线索、无关配置和排查经过全都堆成一段冗长文字来触发脚本字数拦截，同时夹带 14,320 bytes。
## Boundaries
<When module dependencies change>
## Verification
- 这也是一段明显超过七十五个字符上限的超长验证步骤描述，故意把测试环境、命令参数、中间输出、预期字段与清理流程全部写进同一句，用来确保脚本严格拦截验证要点超长并报出准确行号，附带 exit 0。
EOF
rc=0
bash "$script" --check "$issue_bad" >"$tmp_dir/iss-bad.out" 2>"$tmp_dir/iss-bad.err" || rc=$?
[[ $rc -eq 1 ]] || fail "invalid issue draft must exit 1, got $rc"
for pat in "summary bullet too long" "verification bullet too long" "raw byte count" "raw exit 0" "unfilled template placeholder" "missing required section: ## Task:"; do
  grep -qF -- "$pat" "$tmp_dir/iss-bad.err" || fail "issue-status --check missing /$pat/: $(cat "$tmp_dir/iss-bad.err")"
done
if bash "$script" --template --check "$issue_ok" >/dev/null 2>"$tmp_dir/err"; then
  fail "--template combined with --check must fail"
fi


issue_code_ok="$tmp_dir/issue-code-ok.md"
cat >"$issue_code_ok" <<'EOF'
## Goal
- **Bug**: 搜索结果不再高亮匹配词，`results.css` 缺少高亮颜色规则。
## Boundaries
- 仅修改 `results.css`，保留 `results.html` 匹配标签。
## Verification
- 输入搜索词后，匹配文本所在 `<span>` 显示为红色。
## Task: 恢复搜索高亮
- [ ] 为 `results.css` 补上匹配词红色前景色。
EOF
bash "$script" --check "$issue_code_ok" >/dev/null || fail "valid issue draft with inline <span> code must pass"

issue_edge="$tmp_dir/issue-edge.md"
cat >"$issue_edge" <<'EOF'
## Goal
- **Bug**: 运行 pytest：42 passed，测试日志共计14320字节，<p>布局标签</p>。
## Boundaries
```mermaid
graphical
  A[cli.py] --> B[executor.py]
```
```mermaid
flowchart LR
  A[one] --> B[two]
```
## Verification
- 环境变量中设定了九十九次重试时，以命令行显式指定的两次为准，并且直接通过执行器传
  入重试策略时仍然只会重试两次，旧版本会忽略调用方传入的策略并静默地重试九十九次。
## Task: <feature slice or bug fix goal>
- [ ] 补上规则 (`<module/file>`)
EOF
rc=0
bash "$script" --check "$issue_edge" >"$tmp_dir/iss-edge.out" 2>"$tmp_dir/iss-edge.err" || rc=$?
[[ $rc -eq 1 ]] || fail "edge-case issue draft must exit 1, got $rc"
for pat in "unfilled template placeholder" "verification bullet too long" "raw test pass count" "raw byte count" "raw HTML layout tag" "at most one mermaid diagram" "unsupported mermaid diagram type" "quote mermaid node labels"; do
  grep -qF -- "$pat" "$tmp_dir/iss-edge.err" || fail "issue-status --check edge missing /$pat/: $(cat "$tmp_dir/iss-edge.err")"
done
for bad_args in "--check '' --template" "--check '' 42" "--check '   ' 42"; do
  if eval "bash \"\$script\" $bad_args" >/dev/null 2>"$tmp_dir/err"; then
    fail "empty --check ($bad_args) must fail"
  fi
  grep -q "non-empty file path" "$tmp_dir/err" || fail "unexpected error for $bad_args: $(cat "$tmp_dir/err")"
done


issue_real_ok="$tmp_dir/issue-real-ok.md"
cat >"$issue_real_ok" <<'EOF'
## Goal
- **Bug**: 代理改写了上游 404 状态码。
## Boundaries
```mermaid
flowchart LR
  A["app/users/[id]/page.tsx"] --> B["读取 jobs[0]"] --> C{"是否命中"} --> D("返回")
```
## Verification
- HTTP 404 passed through the proxy unchanged.
## Task: 保持代理透传 404
- [ ] 移除 `proxy.py` 中的 404 重写分支。
EOF
bash "$script" --check "$issue_real_ok" >/dev/null || fail "quoted bracket/route mermaid and HTTP 404 passed through must pass issue check"

for bad_issue in \
  $'## Goal\n- **Bug**: 短说明。\n## Boundaries\n```mermaid\nflowchart LR\n  A{是否重试} --> B["结束"]\n```\n## Verification\n- 行为一致。\n## Task: 修复\n- [ ] 修改。\n' \
  $'## Goal\n- **Bug**: 短说明。\n## Boundaries\n```mermaid\nflowchart LR\n  A(开始) --> B["结束"]\n```\n## Verification\n- 行为一致。\n## Task: 修复\n- [ ] 修改。\n' \
  $'## Goal\n- **Bug**: 短说明。\n## Boundaries\n- 仅改单文件。\n## Verification\n- 42 个单元测试通过。\n## Task: 修复\n- [ ] 修改。\n' \
  $'## Goal\n- **Bug**: 短说明。\n## Boundaries\n- 仅改单文件。\n## Verification\n- 42 个测试用例全部通过。\n## Task: 修复\n- [ ] 修改。\n' \
  $'## Goal\n- **Bug**: 短说明。\n## Boundaries\n- 仅改单文件。\n## Verification\n- **环境变量中设定了九十九次重试时，以命令行显式指定的两次为准，并且直接通过执行器传\n  入重试策略时仍然只会重试两次，旧版本会忽略调用方传入的策略并静默地重试九十九次。**\n## Task: 修复\n- [ ] 修改。\n'; do
  printf '%s' "$bad_issue" >"$tmp_dir/iss-case.md"
  if bash "$script" --check "$tmp_dir/iss-case.md" >/dev/null 2>"$tmp_dir/iss-case.err"; then
    fail "expected issue-status --check failure for case"
  fi
done


for noise_line in 'pytest：42 passed。' "pytest：\`42 passed\`。" 'pytest: 42 passed locally.'; do
  cat >"$tmp_dir/iss-noise.md" <<EOF
## Goal
- **Bug**: 短说明。
## Boundaries
- 仅改单文件。
## Verification
- $noise_line
## Task: 修复
- [ ] 修改。
EOF
  rc=0
  bash "$script" --check "$tmp_dir/iss-noise.md" >/dev/null 2>"$tmp_dir/iss-noise.err" || rc=$?
  [[ $rc -eq 1 ]] || fail "issue-status --check must reject test count ($noise_line), got $rc"
  grep -qF -- "raw test pass count" "$tmp_dir/iss-noise.err" || fail "issue-status --check wrong error for ($noise_line): $(cat "$tmp_dir/iss-noise.err")"
done

echo "[OK] issue-status.sh"
