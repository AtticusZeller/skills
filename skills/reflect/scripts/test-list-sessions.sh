#!/usr/bin/env bash
set -euo pipefail

script="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/list-sessions.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

fail() { echo "[FAIL] $*" >&2; exit 1; }
pass() { echo "[PASS] $*"; }

work="$tmp/work"
other="$tmp/other"
mkdir -p "$work" "$other"
work="$(cd "$work" && pwd -P)"
export CLAUDE_PROJECTS_DIR="$tmp/claude" CODEX_SESSIONS_DIR="$tmp/codex" PI_SESSIONS_DIR="$tmp/pi"
mkdir -p "$CLAUDE_PROJECTS_DIR/slug/s1/subagents" "$CODEX_SESSIONS_DIR/2026/11/29" "$PI_SESSIONS_DIR/slug"

# Claude Code: cwd appears after a few non-matching lines; the file is large enough that an
# early-exiting grep in a pipe would trip pipefail.
{
  echo '{"type":"summary"}'
  printf '{"type":"user","cwd":"%s"}\n' "$work"
  pad="$(printf 'x%.0s' $(seq 1 4096))"
  for _ in $(seq 1 60); do printf '{"type":"assistant","text":"%s"}\n' "$pad"; done
} >"$CLAUDE_PROJECTS_DIR/slug/s1.jsonl"
printf '{"cwd":"%s"}\n' "$work" >"$CLAUDE_PROJECTS_DIR/slug/s1/subagents/agent.jsonl"
printf '{"type":"session_meta","payload":{"cwd": "%s"}}\n' "$work" >"$CODEX_SESSIONS_DIR/2026/11/29/rollout-a.jsonl"
printf '{"type":"session","cwd":"%s"}\n' "$work" >"$PI_SESSIONS_DIR/slug/p1.jsonl"
printf '{"type":"session","cwd":"%s"}\n' "$other" >"$PI_SESSIONS_DIR/slug/p2.jsonl"
printf '{"type":"session","cwd":"%s/sub"}\n' "$work" >"$PI_SESSIONS_DIR/slug/p3.jsonl"
old="$PI_SESSIONS_DIR/slug/p-old.jsonl"
printf '{"type":"session","cwd":"%s"}\n' "$work" >"$old"

touch -t 202611290101 "$CODEX_SESSIONS_DIR/2026/11/29/rollout-a.jsonl"
touch -t 202611290202 "$CLAUDE_PROJECTS_DIR/slug/s1.jsonl"
touch -t 202611290303 "$PI_SESSIONS_DIR/slug/p1.jsonl"
touch -t 200001010000 "$old"

out="$("$script" --cwd "$work" --days 100000)"
harnesses="$(cut -f2 <<<"$out" | paste -sd, -)"
[[ "$harnesses" == "pi,claude-code,codex,pi" ]] || fail "order or filtering: $harnesses"$'\n'"$out"
grep -q 'subagents' <<<"$out" && fail "subagent transcript listed"
grep -qE 'p2|p3' <<<"$out" && fail "other cwd listed"
pass "matches exact cwd across harnesses, newest first, skips subagents"

out="$("$script" --cwd "$work" --days 100000 --limit 2)"
[[ "$(wc -l <<<"$out")" -eq 2 ]] || fail "limit not applied"
pass "applies --limit"

out="$("$script" --cwd "$work" --days 30)"
grep -q 'p-old' <<<"$out" && fail "old session not filtered by --days"
pass "filters by --days"

if "$script" --cwd "$tmp/missing" >/dev/null 2>&1; then fail "missing cwd accepted"; fi
if "$script" --days x >/dev/null 2>&1; then fail "non-integer --days accepted"; fi
pass "rejects invalid arguments"
