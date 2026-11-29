#!/usr/bin/env bash
# Read and act on the X feed in an Orca browser tab.
#
# Usage: PAGE=<browserPageId> x-feed.sh extract
#        PAGE=<browserPageId> x-feed.sh like|notint <https://x.com/<user>/status/<id>>
#        PAGE=<browserPageId> x-feed.sh fewer <@handle>
#
# extract prints the visible posts as a JSON array. Actions click with real mouse
# coordinates and print "<mode> <target> <status>"; status is ok, already, notfound,
# nobutton, notliked, nomenu or cap. Each ok action is appended to RUN_LOG, which also
# enforces the per-run caps (like 50, notint 15, fewer 15). Exit: 0 ok/already,
# 1 not done, 2 usage or cap.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
orca="${ORCA_CLI_COMMAND:-orca}"
page="${PAGE:?set PAGE to the browserPageId of the x.com tab}"
run_log="${RUN_LOG:-${TMPDIR:-/tmp}/info-radar-$page-$(date +%Y%m%d).log}"
mode="${1:-}"
target="${2:-}"

usage() { sed -n '4,6p' "$0" | sed 's/^# //' >&2; exit 2; }
say() { echo "$mode $target $1"; }

page_eval() {
  local expr out
  expr="($(<"$here/x-page.js"))($(jq -cn --arg op "$1" '$op'), ${2:-null})"
  out="$("$orca" eval --page "$page" --expression "$expr" --json 2>/dev/null)" || true
  if [[ "$(jq -r '.ok // false' <<<"$out" 2>/dev/null)" != true ]]; then
    echo "eval failed: $(jq -r '.error.message // "no response"' <<<"$out" 2>/dev/null)" >&2
    return 1
  fi
  jq -r '.result.result' <<<"$out"
}

click_json() {
  local x y
  x="$(jq -r .x <<<"$1")"
  y="$(jq -r .y <<<"$1")"
  "$orca" mouse move --page "$page" --x "$x" --y "$y" --json >/dev/null
  sleep "0.$((RANDOM % 4 + 2))"
  "$orca" mouse down --page "$page" --json >/dev/null
  "$orca" mouse up --page "$page" --json >/dev/null
}

done_count() {
  [[ -f "$run_log" ]] || { echo 0; return; }
  awk -v m="$mode" '$2 == m { n++ } END { print n + 0 }' "$run_log"
}

cap_for() { case "$1" in like) echo 50 ;; *) echo 15 ;; esac; }

record() { echo "$(date +%s) $mode $target" >>"$run_log"; }

# A post that scrolled out of view is searched for above first, then below.
find_post() {
  local arg="$1" dir
  for dir in '' up up up up down down down down down down; do
    if [[ -n "$dir" ]]; then
      "$orca" scroll --page "$page" --direction "$dir" --amount 900 --json >/dev/null
      sleep 1.5
    fi
    [[ "$(page_eval has "$arg")" == yes ]] && return 0
  done
  return 1
}

# Measures twice: the first call scrolls the element into view, the second reads its
# settled position.
locate() {
  local pos
  pos="$(page_eval "$@")"
  [[ "$(jq -r .status <<<"$pos")" == ok ]] || { echo "$pos"; return; }
  sleep "1.$((RANDOM % 9))"
  page_eval "$@"
}

case "$mode" in
  extract)
    page_eval extract
    exit
    ;;
  like | notint)
    [[ "$target" =~ ^https://x\.com/[A-Za-z0-9_]{1,15}/status/[0-9]+$ ]] || usage
    arg="$(jq -cn --arg url "$target" --arg button "$([[ $mode == like ]] && echo like || echo caret)" '{url: $url, button: $button}')"
    ;;
  fewer)
    [[ "$target" =~ ^@?[A-Za-z0-9_]{1,15}$ ]] || usage
    arg="$(jq -cn --arg handle "$target" '{handle: $handle}')"
    ;;
  *) usage ;;
esac

if (($(done_count) >= $(cap_for "$mode"))); then
  say cap
  exit 2
fi

if [[ "$mode" == fewer ]]; then
  pos="$(locate fewer "$arg")"
else
  find_post "$arg" || { say notfound; exit 1; }
  pos="$(locate button "$arg")"
fi
st="$(jq -r .status <<<"$pos" 2>/dev/null)" || true
st="${st:-error}"
[[ "$st" == already ]] && { say already; exit 0; }
[[ "$st" == ok ]] || { say "$st"; exit 1; }
click_json "$pos"
sleep 1.5

case "$mode" in
  like)
    st="$(page_eval liked "$arg")"
    [[ "$st" == liked ]] || { say "$st"; exit 1; }
    ;;
  notint)
    pos="$(page_eval menuitem)"
    if [[ "$(jq -r .status <<<"$pos")" != ok ]]; then
      "$orca" keypress --page "$page" --key Escape --json >/dev/null
      say nomenu
      exit 1
    fi
    click_json "$pos"
    ;;
esac

record
say ok
sleep "$((RANDOM % 4 + 2)).$((RANDOM % 10))"
