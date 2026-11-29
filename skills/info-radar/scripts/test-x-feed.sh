#!/usr/bin/env bash
# Regression test for x-feed.sh against a fake orca CLI: argument validation, JS
# escaping, status reporting, real-mouse clicks, and per-run caps. No browser needed.
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
script="$here/x-feed.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

fails=0
pass() { printf '  PASS  %s\n' "$1"; }
fail() { printf '  FAIL  %s\n' "$1"; fails=$((fails + 1)); }

mkdir -p "$tmp/bin"
# Fake orca: logs each call, checks that every --expression is valid JavaScript, and
# answers eval with the next line of $tmp/replies ("ERR <msg>" for a failed eval).
cat >"$tmp/bin/orca" <<'EOF'
#!/usr/bin/env bash
echo "$*" | cut -c1-40 >>"$FAKE/calls"
if [[ "$1" == eval ]]; then
  while [[ $# -gt 0 && "$1" != --expression ]]; do shift; done
  printf '%s\n' "$2" >"$FAKE/expr.js"
  node --check "$FAKE/expr.js" 2>>"$FAKE/syntax" || echo bad >>"$FAKE/syntax_errors"
  reply="$(head -n1 "$FAKE/replies")"
  sed -i.bak 1d "$FAKE/replies"
  if [[ "$reply" == ERR* ]]; then
    jq -cn --arg m "${reply#ERR }" '{ok: false, error: {message: $m}}'
    exit 1
  fi
  jq -cn --arg r "$reply" '{ok: true, result: {result: $r}}'
else
  echo '{"ok":true}'
fi
EOF
printf '#!/bin/sh\n' >"$tmp/bin/sleep"
chmod +x "$tmp/bin/orca" "$tmp/bin/sleep"

url=https://x.com/someone/status/123
ok_pos='{"status":"ok","x":10,"y":20}'

# run <name> <replies...> -- <args...>: runs x-feed.sh with fresh fake state.
run() {
  local name="$1"
  shift
  rm -f "$tmp"/{calls,replies,syntax_errors,run.log}
  : >"$tmp/calls"
  : >"$tmp/replies"
  while [[ "$1" != -- ]]; do printf '%s\n' "$1" >>"$tmp/replies"; shift; done
  shift
  out="$(FAKE="$tmp" PATH="$tmp/bin:$PATH" ORCA_CLI_COMMAND=orca PAGE=p1 RUN_LOG="$tmp/run.log" \
    bash "$script" "$@" 2>/dev/null)"
  rc=$?
  [[ ! -s "$tmp/syntax_errors" ]] || fail "$name: an eval expression is not valid JavaScript"
}
calls() { grep -c "^$1" "$tmp/calls"; }

echo "test-x-feed.sh"
bash -n "$script" && pass "syntax valid" || fail "syntax error"
command -v node >/dev/null || { echo "node is required" >&2; exit 1; }

run extract '[{"link":null}]' -- extract
[[ $rc == 0 && "$out" == '[{"link":null}]' ]] && pass "extract prints the page result" || fail "extract: rc=$rc out=$out"

run like-ok yes "$ok_pos" "$ok_pos" liked -- like "$url"
[[ $rc == 0 && "$out" == "like $url ok" ]] && pass "like reports ok" || fail "like ok: rc=$rc out=$out"
[[ $(calls 'mouse down') == 1 && $(calls 'mouse up') == 1 ]] && pass "like clicks once with the mouse" || fail "like: mouse calls wrong"
[[ $(wc -l <"$tmp/run.log") == 1 ]] && pass "like is recorded in RUN_LOG" || fail "like: RUN_LOG not written"

run like-already yes '{"status":"already"}' -- like "$url"
[[ $rc == 0 && "$out" == "like $url already" && $(calls 'mouse down') == 0 ]] && pass "already-liked post is not clicked" || fail "already: rc=$rc out=$out"

run like-notfound no no no no no no no no no no no -- like "$url"
[[ $rc == 1 && "$out" == "like $url notfound" && $(calls 'mouse') == 0 ]] && pass "missing post reports notfound after scrolling" || fail "notfound: rc=$rc out=$out"
[[ $(calls scroll) == 10 ]] && pass "missing post scrolls up then down" || fail "notfound: expected 10 scrolls"

run like-scrollback no no yes "$ok_pos" "$ok_pos" liked -- like "$url"
[[ $rc == 0 && $(calls scroll) == 2 ]] && pass "post that left the viewport is found by scrolling back" || fail "scrollback: rc=$rc out=$out"

run notint-nomenu yes "$ok_pos" "$ok_pos" '{"status":"nomenu"}' -- notint "$url"
[[ $rc == 1 && "$out" == "notint $url nomenu" && $(calls keypress) == 1 ]] && pass "missing menu item reports nomenu and closes the menu" || fail "nomenu: rc=$rc out=$out"
[[ ! -s "$tmp/run.log" ]] && pass "failed action is not recorded" || fail "nomenu: recorded in RUN_LOG"

run notint-ok yes "$ok_pos" "$ok_pos" "$ok_pos" -- notint "$url"
[[ $rc == 0 && "$out" == "notint $url ok" && $(calls 'mouse down') == 2 ]] && pass "notint clicks the caret then the menu item" || fail "notint ok: rc=$rc out=$out"

run fewer-notfound '{"status":"notfound"}' -- fewer @someone
[[ $rc == 1 && "$out" == "fewer @someone notfound" ]] && pass "fewer reports notfound" || fail "fewer: rc=$rc out=$out"

run eval-error "ERR boom" -- like "$url"
[[ $rc == 1 && $(calls 'mouse') == 0 ]] && pass "eval error does not click" || fail "eval error: rc=$rc out=$out"

for bad in "https://x.com/a/status/1');alert(1);('" "https://evil.com/a/status/1" "x"; do
  run "bad-url" -- like "$bad"
  [[ $rc == 2 && ! -s "$tmp/calls" ]] || fail "unsafe URL accepted: $bad"
done
run bad-handle -- fewer "a'b"
[[ $rc == 2 && ! -s "$tmp/calls" ]] && pass "unsafe URLs and handles are rejected before any orca call" || fail "unsafe handle accepted"

: >"$tmp/run.log.seed"
for _ in $(seq 50); do echo "0 like $url" >>"$tmp/run.log.seed"; done
rm -f "$tmp"/{calls,replies}
: >"$tmp/calls"
cp "$tmp/run.log.seed" "$tmp/run.log"
out="$(FAKE="$tmp" PATH="$tmp/bin:$PATH" ORCA_CLI_COMMAND=orca PAGE=p1 RUN_LOG="$tmp/run.log" bash "$script" like "$url" 2>/dev/null)"
rc=$?
[[ $rc == 2 && "$out" == "like $url cap" && ! -s "$tmp/calls" ]] && pass "like cap of 50 stops before any orca call" || fail "cap: rc=$rc out=$out"

echo
if ((fails)); then
  echo "$fails failure(s)"
  exit 1
fi
echo "all passed"
