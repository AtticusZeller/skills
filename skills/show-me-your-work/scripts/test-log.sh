#!/usr/bin/env bash
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
log_sh="$here/log.sh"
header_ref="$here/../references/decisions-header.tsv"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

fail() {
  printf '[FAIL] %s\n' "$*" >&2
  exit 1
}

assert_eq() {
  local label="$1"
  local actual="$2"
  local expected="$3"
  if [[ "$actual" != "$expected" ]]; then
    fail "$label: expected [$expected], got [$actual]"
  fi
}

assert_exit_2() {
  local label="$1"
  shift
  local status=0
  local err=""
  err="$("$@" 2>&1 >/dev/null)" || status=$?
  assert_eq "$label exit status" "$status" "2"
  [[ "$err" == *"Usage:"* ]] || fail "$label stderr missing Usage: [$err]"
}

expected_header="$(cat "$header_ref")"
assert_eq "header reference" "$expected_header" $'ts\tphase\tdecision\twhy\tevidence\tresult'

log1="$tmp/decisions.tsv"
LOG_TS="2026-06-01T10:00:00Z" "$log_sh" "$log1" \
  "scope" \
  "split migration into two PRs" \
  "keep schema changes reviewable separately" \
  "commit 1a2b3c4" \
  "approved"

assert_eq "missing file line count" "$(wc -l <"$log1" | tr -d ' ')" "2"
assert_eq "missing file header" "$(sed -n '1p' "$log1")" "$expected_header"
assert_eq "first row" "$(sed -n '2p' "$log1")" \
  $'2026-06-01T10:00:00Z\tscope\tsplit migration into two PRs\tkeep schema changes reviewable separately\tcommit 1a2b3c4\tapproved'

LOG_TS="2026-06-01T10:15:00Z" "$log_sh" "$log1" \
  "verify" \
  "ran unit suite with a=b x+y foo@bar and 100% pass" \
  "prove parser handles punctuation and literal \\t cleanly" \
  "pytest tests/test_parser.py" \
  "tests green, pixel-diff 0"

assert_eq "append line count" "$(wc -l <"$log1" | tr -d ' ')" "3"
assert_eq "header appears once" "$(grep -c '^ts	phase	decision	why	evidence	result$' "$log1")" "1"
assert_eq "normal cells untouched" "$(sed -n '3p' "$log1")" \
  $'2026-06-01T10:15:00Z\tverify\tran unit suite with a=b x+y foo@bar and 100% pass\tprove parser handles punctuation and literal \\t cleanly\tpytest tests/test_parser.py\ttests green, pixel-diff 0'

LOG_TS="2026-06-01T10:30:00Z" "$log_sh" "$log1" \
  "start" \
  "resumed after handoff; prior rows 2026-06-01T10:00:00Z..2026-06-01T10:15:00Z" \
  "continue verification in fresh session" \
  "session run-20260601-b" \
  "open"

assert_eq "start row count" "$(wc -l <"$log1" | tr -d ' ')" "4"
assert_eq "start row content" "$(sed -n '4p' "$log1")" \
  $'2026-06-01T10:30:00Z\tstart\tresumed after handoff; prior rows 2026-06-01T10:00:00Z..2026-06-01T10:15:00Z\tcontinue verification in fresh session\tsession run-20260601-b\topen'

empty_log="$tmp/empty.tsv"
: >"$empty_log"
LOG_TS="2026-06-01T11:00:00Z" "$log_sh" "$empty_log" \
  "init" "created from empty file" "verify empty file gets header" "empty.tsv" "ready"

assert_eq "empty file line count" "$(wc -l <"$empty_log" | tr -d ' ')" "2"
assert_eq "empty file header" "$(sed -n '1p' "$empty_log")" "$expected_header"

san_log="$tmp/sanitize.tsv"
LOG_TS="2026-06-01T12:00:00Z" "$log_sh" "$san_log" \
  $'phase\tone' \
  $'line1\nline2\r\nline3\rline4' \
  $'why\twith\ttabs' \
  $'path/a\npath/b' \
  $'ok\r\ndone'

assert_eq "sanitized line count" "$(wc -l <"$san_log" | tr -d ' ')" "2"
san_row="$(sed -n '2p' "$san_log")"
assert_eq "sanitized row" "$san_row" \
  $'2026-06-01T12:00:00Z\tphase one\tline1 line2 line3 line4\twhy with tabs\tpath/a path/b\tok done'
tab_count="$(printf '%s' "$san_row" | tr -cd '\t' | wc -c | tr -d ' ')"
assert_eq "sanitized tab count" "$tab_count" "5"

formula_log="$tmp/formula.tsv"
LOG_TS="2026-06-01T13:00:00Z" "$log_sh" "$formula_log" \
  "formula" \
  "=SUM(A1:A2)" \
  "+1+1" \
  "-rf /tmp/x" \
  "@import(x)"

assert_eq "formula escaping row" "$(sed -n '2p' "$formula_log")" \
  $'2026-06-01T13:00:00Z\tformula\t\'=SUM(A1:A2)\t\'+1+1\t\'-rf /tmp/x\t\'@import(x)'

LOG_TS="2026-06-01T13:05:00Z" "$log_sh" "$formula_log" \
  "-prefixed" "plain" "plain" "plain" "plain"

assert_eq "formula escaping phase" "$(sed -n '3p' "$formula_log")" \
  $'2026-06-01T13:05:00Z\t\'-prefixed\tplain\tplain\tplain\tplain'

nested_log="$tmp/deep/nested/.audit/feature-a.tsv"
env -u LOG_TS "$log_sh" "$nested_log" \
  "build" "created nested log" "verify parent dirs and live UTC ts" "nested.tsv" "passed"

[[ -f "$nested_log" ]] || fail "nested log not created"
live_ts="$(sed -n '2p' "$nested_log" | cut -f1)"
[[ "$live_ts" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$ ]] ||
  fail "unexpected UTC timestamp format: [$live_ts]"

assert_help() {
  local flag="$1"
  local out=""
  local err_file="$tmp/help.err"
  local status=0
  out="$("$log_sh" "$flag" 2>"$err_file")" || status=$?
  assert_eq "$flag exit status" "$status" "0"
  assert_eq "$flag stderr empty" "$(cat "$err_file")" ""
  [[ "$out" == *"Usage:"* ]] || fail "$flag stdout missing Usage: [$out]"
  [[ "$out" == *"LOG_TS"* ]] || fail "$flag stdout missing LOG_TS: [$out]"
  [[ "$out" == *"formula injection"* ]] || fail "$flag stdout missing sanitization detail: [$out]"
}

assert_help "--help"
assert_help "-h"

untouched_dir="$tmp/should-not-exist"
assert_exit_2 "no args" "$log_sh"
assert_exit_2 "help with extra arg" "$log_sh" --help extra
assert_exit_2 "too few args" "$log_sh" "$untouched_dir/a.tsv" "p" "d" "w" "e"
assert_exit_2 "too many args" "$log_sh" "$untouched_dir/a.tsv" "p" "d" "w" "e" "r" "extra"
assert_exit_2 "empty logfile" "$log_sh" "" "p" "d" "w" "e" "r"
assert_exit_2 "empty phase" "$log_sh" "$untouched_dir/a.tsv" "" "d" "w" "e" "r"
assert_exit_2 "whitespace phase" "$log_sh" "$untouched_dir/a.tsv" "   " "d" "w" "e" "r"
[[ ! -e "$untouched_dir" ]] || fail "invalid invocation created parent directory"

printf '[PASS] show-me-your-work log.sh regression suite\n'
