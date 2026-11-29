#!/usr/bin/env bash
set -euo pipefail

script="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/list-sessions.py"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

fail() { echo "[FAIL] $*" >&2; exit 1; }
pass() { echo "[PASS] $*"; }
json_str() { uv run --no-project python -I -c 'import json, sys; print(json.dumps(sys.argv[1]))' "$1"; }

work="$tmp/work"
other="$tmp/other"
mkdir -p "$work" "$other"
work="$(cd "$work" && pwd -P)"
other="$(cd "$other" && pwd -P)"
w="$(json_str "$work")"
o="$(json_str "$other")"
export CLAUDE_PROJECTS_DIR="$tmp/claude" CODEX_SESSIONS_DIR="$tmp/codex" PI_SESSIONS_DIR="$tmp/pi"
mkdir -p "$CLAUDE_PROJECTS_DIR/slug/s1/subagents" "$CODEX_SESSIONS_DIR/2026/11/29" "$PI_SESSIONS_DIR/slug"

{
  echo '{"type":"summary","sessionId":"s1"}'
  printf '{"type":"user","cwd":%s,"sessionId":"s1"}\n' "$w"
  pad="$(printf 'x%.0s' $(seq 1 4096))"
  for _ in $(seq 1 60); do printf '{"type":"assistant","text":"%s"}\n' "$pad"; done
} >"$CLAUDE_PROJECTS_DIR/slug/s1.jsonl"
printf '{"cwd":%s,"sessionId":"a"}\n' "$w" >"$CLAUDE_PROJECTS_DIR/slug/s1/subagents/agent.jsonl"
printf '{"type":"session_meta","payload":{"cwd": %s}}\n' "$w" >"$CODEX_SESSIONS_DIR/2026/11/29/rollout-a.jsonl"
printf '{"type":"session","cwd":%s}\n' "$w" >"$PI_SESSIONS_DIR/slug/p1.jsonl"
printf '{"type":"session","cwd":%s}\n' "$o" >"$PI_SESSIONS_DIR/slug/p2.jsonl"
printf '{"type":"session","cwd":"%s/sub"}\n' "$work" >"$PI_SESSIONS_DIR/slug/p3.jsonl"
# Decoys: sessions of another directory that mention this one outside their metadata.
printf '{"type":"session","cwd":%s}\n{"type":"custom","data":{"cwd":%s}}\n' "$o" "$w" >"$PI_SESSIONS_DIR/slug/decoy.jsonl"
printf '{"type":"session_meta","payload":{"cwd":%s}}\n{"type":"event","payload":{"cwd":%s}}\n' "$o" "$w" \
  >"$CODEX_SESSIONS_DIR/2026/11/29/rollout-decoy.jsonl"
printf '{"type":"user","sessionId":"d","message":{"cwd":%s}}\n{"type":"user","cwd":%s,"sessionId":"d"}\n' "$w" "$o" \
  >"$CLAUDE_PROJECTS_DIR/slug/decoy.jsonl"
old="$PI_SESSIONS_DIR/slug/p-old.jsonl"
printf '{"type":"session","cwd":%s}\n' "$w" >"$old"

touch -t 202611290101 "$CODEX_SESSIONS_DIR/2026/11/29/rollout-a.jsonl"
touch -t 202611290202 "$CLAUDE_PROJECTS_DIR/slug/s1.jsonl"
touch -t 202611290303 "$PI_SESSIONS_DIR/slug/p1.jsonl"
touch -t 200001010000 "$old"

out="$("$script" --cwd "$work" --days 100000)"
harnesses="$(cut -f2 <<<"$out" | paste -sd, -)"
[[ "$harnesses" == "pi,claude-code,codex,pi" ]] || fail "order or filtering: $harnesses"$'\n'"$out"
grep -q 'subagents' <<<"$out" && fail "subagent transcript listed"
grep -qE 'p2|p3|decoy' <<<"$out" && fail "other directory listed: $out"
pass "matches session metadata cwd across harnesses, newest first, skips subagents"

out="$("$script" --cwd "$other" --days 100000)"
[[ "$(grep -c decoy <<<"$out")" -eq 3 ]] || fail "decoys not listed for their own directory: $out"
pass "a cwd outside the session metadata never decides the directory"

quoted="$tmp/has \"quote\" and \\ slash"
mkdir -p "$quoted"
quoted="$(cd "$quoted" && pwd -P)"
printf '{"type":"session","cwd":%s}\n' "$(json_str "$quoted")" >"$PI_SESSIONS_DIR/slug/quoted.jsonl"
out="$("$script" --cwd "$quoted" --days 100000)"
grep -q 'quoted.jsonl' <<<"$out" || fail "JSON-escaped path not matched: $out"
pass "matches a directory whose JSON form is escaped"

out="$("$script" --cwd "$work" --days 100000 --limit 2)"
[[ "$(wc -l <<<"$out")" -eq 2 ]] || fail "limit not applied"
pass "applies --limit"

out="$("$script" --cwd "$work" --days 30)"
grep -q 'p-old' <<<"$out" && fail "old session not filtered by --days"
pass "filters by --days"

for i in $(seq 1 4000); do printf '{"type":"session","cwd":%s}\n' "$w" >"$PI_SESSIONS_DIR/slug/bulk-$i.jsonl"; done
status=0
out="$("$script" --cwd "$work" --days 100000 --limit 2)" || status=$?
[[ "$status" -eq 0 ]] || fail "large input with --limit exited $status"
[[ "$(wc -l <<<"$out")" -eq 2 ]] || fail "large input with --limit printed $(wc -l <<<"$out") lines"
pass "large input truncated by --limit exits 0"

if "$script" --cwd "$tmp/missing" >/dev/null 2>&1; then fail "missing cwd accepted"; fi
if "$script" --days x >/dev/null 2>&1; then fail "non-integer --days accepted"; fi
pass "rejects invalid arguments"
