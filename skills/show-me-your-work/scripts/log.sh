#!/usr/bin/env bash
set -euo pipefail

usage() {
  local prog
  prog="$(basename "$0")"
  cat <<EOF
Usage: $prog <logfile> <phase> <decision> <why> <evidence> <result>
       $prog -h | --help

Append one sanitized row to a 6-column TSV decision log (ts, phase, decision,
why, evidence, result).

Creates missing parent directories, writes the canonical header when <logfile>
is absent or empty, stamps UTC ISO-8601 ts (override with LOG_TS), collapses
tabs and CR/LF bytes to spaces, and prefixes cells starting with =, +, -, or @
with ' to neutralize spreadsheet formula injection.
EOF
}

if [[ $# -eq 1 && ( "$1" == "-h" || "$1" == "--help" ) ]]; then
  usage
  exit 0
fi

if [[ $# -ne 6 ]]; then
  usage >&2
  exit 2
fi

logfile="$1"
phase="$2"
decision="$3"
why="$4"
evidence="$5"
result="$6"

if [[ -z "$logfile" || -z "${phase//[[:space:]]/}" ]]; then
  usage >&2
  exit 2
fi

sanitize_cell() {
  local cell="$1"
  cell="${cell//$'\r\n'/ }"
  cell="${cell//$'\t'/ }"
  cell="${cell//$'\r'/ }"
  cell="${cell//$'\n'/ }"
  case "$cell" in
    '='*|'+'*|'-'*|'@'*) cell="'$cell" ;;
  esac
  sanitized="$cell"
}

ts_raw="${LOG_TS:-$(date -u '+%Y-%m-%dT%H:%M:%SZ')}"
sanitize_cell "$ts_raw"
ts="$sanitized"
sanitize_cell "$phase"
phase="$sanitized"
sanitize_cell "$decision"
decision="$sanitized"
sanitize_cell "$why"
why="$sanitized"
sanitize_cell "$evidence"
evidence="$sanitized"
sanitize_cell "$result"
result="$sanitized"

mkdir -p -- "$(dirname -- "$logfile")"

if [[ ! -s "$logfile" ]]; then
  printf 'ts\tphase\tdecision\twhy\tevidence\tresult\n' >"$logfile"
fi

printf '%s\t%s\t%s\t%s\t%s\t%s\n' \
  "$ts" "$phase" "$decision" "$why" "$evidence" "$result" >>"$logfile"
