#!/usr/bin/env bash
set -euo pipefail

script="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/list-sessions.py"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

fail() { echo "[FAIL] $*" >&2; exit 1; }
pass() { echo "[PASS] $*"; }
json_str() { uv run --no-project python -I -c 'import json, sys; print(json.dumps(sys.argv[1]))' "$1"; }
ag_transcript() {
  local root="$1" cid="$2"
  local path="$root/brain/$cid/.system_generated/logs/transcript.jsonl"
  mkdir -p "$(dirname "$path")"
  printf '{"step":1}\n' >"$path"
  printf '%s\n' "$path"
}

work="$tmp/work"
other="$tmp/other"
mkdir -p "$work" "$other"
work="$(cd "$work" && pwd -P)"
other="$(cd "$other" && pwd -P)"
w="$(json_str "$work")"
o="$(json_str "$other")"
export CLAUDE_PROJECTS_DIR="$tmp/claude" CODEX_SESSIONS_DIR="$tmp/codex" PI_SESSIONS_DIR="$tmp/pi"
export ANTIGRAVITY_DIR="$tmp/antigravity"
mkdir -p "$CLAUDE_PROJECTS_DIR/slug/s1/subagents" "$CODEX_SESSIONS_DIR/2026/11/29" "$PI_SESSIONS_DIR/slug" "$ANTIGRAVITY_DIR"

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

ag_db_1="$(ag_transcript "$ANTIGRAVITY_DIR" "ag-db-1")"
ag_multi="$(ag_transcript "$ANTIGRAVITY_DIR" "ag-multi")"
ag_other="$(ag_transcript "$ANTIGRAVITY_DIR" "ag-other")"
ag_sub="$(ag_transcript "$ANTIGRAVITY_DIR" "ag-sub")"
ag_old="$(ag_transcript "$ANTIGRAVITY_DIR" "ag-old")"
ag_db_wins="$(ag_transcript "$ANTIGRAVITY_DIR" "ag-db-wins")"
ag_hist_only="$(ag_transcript "$ANTIGRAVITY_DIR" "ag-hist-only")"

uv run --no-project python -I - "$ANTIGRAVITY_DIR/conversation_summaries.db" "$work" "$other" <<'PY'
import json, pathlib, sqlite3, sys

db_path, work, other = sys.argv[1], sys.argv[2], sys.argv[3]
work_uri = pathlib.Path(work).as_uri()
other_uri = pathlib.Path(other).as_uri()
sub_uri = pathlib.Path(work, "sub").as_uri()

conn = sqlite3.connect(db_path)
conn.execute(
    "CREATE TABLE conversation_summaries ("
    "conversation_id TEXT PRIMARY KEY, workspace_uris TEXT NOT NULL, last_modified_time DATETIME NOT NULL)"
)
rows = [
    ("ag-db-1", json.dumps([work_uri]), "2026-11-29 04:04:00+00:00"),
    ("ag-multi", json.dumps([other_uri, work_uri]), "2026-11-29 01:30:00+00:00"),
    ("ag-other", json.dumps([other_uri]), "2026-11-29 02:00:00+00:00"),
    ("ag-sub", json.dumps([sub_uri]), "2026-11-29 02:10:00+00:00"),
    ("ag-missing", json.dumps([work_uri]), "2026-11-29 04:05:00+00:00"),
    ("ag-old", json.dumps([work_uri]), "2000-01-01 00:00:00+00:00"),
    ("ag-db-wins", json.dumps([other_uri]), "2026-11-29 03:30:00+00:00"),
]
conn.executemany("INSERT INTO conversation_summaries VALUES (?, ?, ?)", rows)
conn.commit()
conn.close()
PY

{
  printf '{"conversationId":"ag-db-1","workspace":%s}\n' "$w"
  printf '{"conversationId":"ag-db-wins","workspace":%s}\n' "$w"
  printf '{"conversationId":"ag-hist-only","workspace":%s}\n' "$w"
  printf '{"conversationId":"ag-hist-only","workspace":%s}\n' "$w"
  printf '{"conversationId":"ag-hist-missing","workspace":%s}\n' "$w"
  printf '{"conversationId":"../escape","workspace":%s}\n' "$w"
  printf '{"workspace":%s}\n' "$w"
} >"$ANTIGRAVITY_DIR/history.jsonl"

touch -t 202611290101 "$CODEX_SESSIONS_DIR/2026/11/29/rollout-a.jsonl"
touch -t 202611290130 "$ag_multi"
touch -t 202611290202 "$CLAUDE_PROJECTS_DIR/slug/s1.jsonl"
touch -t 202611290230 "$ag_hist_only"
touch -t 202611290303 "$PI_SESSIONS_DIR/slug/p1.jsonl"
touch -t 202611290404 "$ag_db_1"
touch -t 202611290330 "$ag_other" "$ag_sub" "$ag_db_wins"
touch -t 200001010001 "$old"
touch -t 200001010000 "$ag_old"

out="$("$script" --cwd "$work" --days 100000)"
harnesses="$(cut -f2 <<<"$out" | paste -sd, -)"
[[ "$harnesses" == "antigravity,pi,antigravity,claude-code,antigravity,codex,pi,antigravity" ]] ||
  fail "order or filtering: $harnesses"$'\n'"$out"
grep -q 'subagents' <<<"$out" && fail "subagent transcript listed"
grep -qE 'p2|p3|decoy|ag-other|ag-sub|ag-missing|ag-db-wins|ag-hist-missing|escape' <<<"$out" &&
  fail "other or invalid session listed: $out"
[[ "$(grep -c 'ag-db-1' <<<"$out")" -eq 1 ]] || fail "ag-db-1 not deduplicated: $out"
[[ "$(grep -c 'ag-hist-only' <<<"$out")" -eq 1 ]] || fail "ag-hist-only not deduplicated: $out"
pass "matches session metadata cwd across all four harnesses, newest first, deduplicates and skips subagents"

out="$("$script" --cwd "$other" --days 100000)"
[[ "$(grep -c decoy <<<"$out")" -eq 3 ]] || fail "decoys not listed for their own directory: $out"
grep -q 'ag-multi' <<<"$out" || fail "multi-workspace Antigravity session missing for second workspace: $out"
grep -q 'ag-other' <<<"$out" || fail "Antigravity other-workspace session missing: $out"
grep -q 'ag-db-wins' <<<"$out" || fail "SQLite primary metadata did not take precedence over history.jsonl: $out"
pass "a cwd outside the session metadata never decides the directory; multi-workspace and DB precedence hold"

quoted="$tmp/has \"quote\" and \\ slash"
mkdir -p "$quoted"
quoted="$(cd "$quoted" && pwd -P)"
printf '{"type":"session","cwd":%s}\n' "$(json_str "$quoted")" >"$PI_SESSIONS_DIR/slug/quoted.jsonl"
ag_quoted="$(ag_transcript "$ANTIGRAVITY_DIR" "ag-quoted")"
touch -t 202611290505 "$ag_quoted"
uv run --no-project python -I - "$ANTIGRAVITY_DIR/conversation_summaries.db" "$quoted" <<'PY'
import json, pathlib, sqlite3, sys

conn = sqlite3.connect(sys.argv[1])
conn.execute(
    "INSERT INTO conversation_summaries VALUES (?, ?, ?)",
    ("ag-quoted", json.dumps([pathlib.Path(sys.argv[2]).as_uri()]), "2026-11-29 05:05:00+00:00"),
)
conn.commit()
conn.close()
PY
out="$("$script" --cwd "$quoted" --days 100000)"
grep -q 'quoted.jsonl' <<<"$out" || fail "JSON-escaped path not matched: $out"
grep -q 'ag-quoted' <<<"$out" || fail "URL-encoded Antigravity path not matched: $out"
pass "matches a directory whose JSON and file URI forms are escaped"

nodb="$tmp/antigravity-no-db"
mkdir -p "$nodb"
ag_nodb="$(ag_transcript "$nodb" "ag-nodb")"
touch -t 202611290606 "$ag_nodb"
{
  printf '{"conversationId":"ag-nodb","workspace":%s}\n' "$w"
  printf '{"conversationId":"ag-nodb","workspace":%s}\n' "$w"
  printf '{"conversationId":"ag-nodb-other","workspace":%s}\n' "$o"
  printf '{"conversationId":"ag-nodb-missing","workspace":%s}\n' "$w"
} >"$nodb/history.jsonl"
out="$(ANTIGRAVITY_DIR="$nodb" "$script" --cwd "$work" --days 100000)"
[[ "$(grep -c 'ag-nodb' <<<"$out")" -eq 1 ]] || fail "history.jsonl fallback without SQLite db failed: $out"
grep -qE 'ag-nodb-other|ag-nodb-missing' <<<"$out" && fail "unexpected fallback session listed: $out"
pass "falls back to history.jsonl when conversation_summaries.db is absent"

out="$("$script" --cwd "$work" --days 100000 --limit 2)"
[[ "$(wc -l <<<"$out")" -eq 2 ]] || fail "limit not applied"
pass "applies --limit"

out="$("$script" --cwd "$work" --days 30)"
grep -qE 'p-old|ag-old' <<<"$out" && fail "old session not filtered by --days: $out"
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
