#!/usr/bin/env bash
set -euo pipefail

usage() {
  printf 'Usage: %s <logfile> <phase> <decision> <why> <evidence> <result>\n' "$(basename "$0")" >&2
}

if [[ $# -ne 6 ]]; then
  usage
  exit 2
fi

logfile="$1"
phase="$2"
decision="$3"
why="$4"
evidence="$5"
result="$6"

if [[ -z "$logfile" || -z "${phase//[[:space:]]/}" ]]; then
  usage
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
