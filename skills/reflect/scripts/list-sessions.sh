#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: list-sessions.sh [--cwd DIR] [--days N] [--limit N]

List recent agent session transcripts (Claude Code, Codex, Pi) whose recorded working
directory is DIR, newest first, as tab-separated lines:

  <modified, UTC ISO-8601>	<harness>	<path>

Options:
  --cwd DIR    working directory the sessions ran in (default: current directory)
  --days N     only files modified in the last N days (default: 14)
  --limit N    print at most N sessions (default: 10)

Roots (override for tests or other layouts):
  CLAUDE_PROJECTS_DIR  default ~/.claude/projects
  CODEX_SESSIONS_DIR   default ~/.codex/sessions
  PI_SESSIONS_DIR      default ~/.pi/agent/sessions
EOF
}

cwd="$PWD"
days=14
limit=10
while [[ $# -gt 0 ]]; do
  case "$1" in
    --cwd) cwd="${2:?--cwd needs a value}"; shift 2 ;;
    --days) days="${2:?--days needs a value}"; shift 2 ;;
    --limit) limit="${2:?--limit needs a value}"; shift 2 ;;
    -h | --help) usage; exit 0 ;;
    *) echo "Unknown argument: $1" >&2; usage >&2; exit 2 ;;
  esac
done
[[ "$days" =~ ^[0-9]+$ && "$limit" =~ ^[0-9]+$ ]] || { echo "--days and --limit take integers" >&2; exit 2; }
cwd="$(cd "$cwd" 2>/dev/null && pwd -P)" || { echo "No such directory: $cwd" >&2; exit 2; }

claude_root="${CLAUDE_PROJECTS_DIR:-$HOME/.claude/projects}"
codex_root="${CODEX_SESSIONS_DIR:-$HOME/.codex/sessions}"
pi_root="${PI_SESSIONS_DIR:-$HOME/.pi/agent/sessions}"

matches_cwd() {   # file -> 0 when one of its first lines records cwd exactly
  # KEEP: process substitution, not a pipe: under pipefail grep -q exits early and head's
  # SIGPIPE would make large transcripts look like non-matches.
  grep -qF -e "\"cwd\":\"$cwd\"" -e "\"cwd\": \"$cwd\"" < <(head -n 50 "$1" 2>/dev/null)
}

scan() {   # harness root maxdepth
  local harness="$1" root="$2" depth="$3" file
  [[ -d "$root" ]] || return 0
  while IFS= read -r file; do
    matches_cwd "$file" || continue
    printf '%s\t%s\t%s\n' "$(date -r "$file" +%s)" "$harness" "$file"
  done < <(find "$root" -maxdepth "$depth" -type f -name '*.jsonl' -mtime "-$days" 2>/dev/null)
}

{
  scan claude-code "$claude_root" 2   # <slug>/<session>.jsonl; skips <session>/subagents/
  scan codex "$codex_root" 4          # YYYY/MM/DD/rollout-*.jsonl
  scan pi "$pi_root" 2                # <slug>/<timestamp>_<id>.jsonl
} | sort -t $'\t' -k1,1nr | head -n "$limit" | while IFS=$'\t' read -r _ harness file; do
  printf '%s\t%s\t%s\n' "$(date -u -r "$file" +%Y-%m-%dT%H:%M:%SZ)" "$harness" "$file"
done
