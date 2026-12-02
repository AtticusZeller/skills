#!/usr/bin/env bash
set -euo pipefail

script="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/patch-id.sh"
tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT

fail() {
  printf '[FAIL] %s\n' "$*" >&2
  exit 1
}

export GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.invalid
export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.invalid

repo="$tmp_dir/repo"
git init --quiet -b main "$repo"
printf 'alpha\nbeta\ngamma\n' >"$repo/app.txt"
printf 'base-only\n' >"$repo/other.txt"
git -C "$repo" add app.txt other.txt
git -C "$repo" commit --quiet -m "init"

git -C "$repo" switch --quiet -c issue-42
printf 'alpha\nbeta-changed\ngamma\n' >"$repo/app.txt"
git -C "$repo" commit --quiet -am "feature commit"
sha_before="$(git -C "$repo" rev-parse HEAD)"

pid_before="$(bash "$script" --repo "$repo" --base main --head HEAD)" ||
  fail "initial patch-id failed"
[[ "$pid_before" =~ ^[0-9a-f]{40}$ ]] || fail "invalid patch-id format: $pid_before"

git -C "$repo" switch --quiet main
printf 'base-only\nunrelated-main-update\n' >"$repo/other.txt"
git -C "$repo" commit --quiet -am "unrelated update on main"

git -C "$repo" switch --quiet issue-42
git -C "$repo" rebase --quiet main
sha_after="$(git -C "$repo" rev-parse HEAD)"
[[ "$sha_before" != "$sha_after" ]] || fail "rebase did not change commit SHA"

pid_after="$(bash "$script" --repo "$repo" --base main)" ||
  fail "post-rebase patch-id failed"
[[ "$pid_after" == "$pid_before" ]] ||
  fail "rebase changed patch-id: before=$pid_before after=$pid_after"

upper_pid="$(tr '[:lower:]' '[:upper:]' <<<"$pid_before")"
out_cmp="$(bash "$script" --repo "$repo" --base main --compare "$upper_pid")" ||
  fail "--compare should exit 0 on matching patch-id"
[[ "$out_cmp" == "$pid_before" ]] || fail "--compare stdout mismatch: $out_cmp"

default_base_pid="$(cd "$repo" && bash "$script")" ||
  fail "default --base/--head inside repo failed"
[[ "$default_base_pid" == "$pid_before" ]] || fail "default base patch-id mismatch"

printf 'alpha\nbeta-changed-again\ngamma\n' >"$repo/app.txt"
git -C "$repo" commit --quiet -am "modify feature"
pid_edited="$(bash "$script" --repo "$repo" --base main --head HEAD)" ||
  fail "edited patch-id failed"
[[ "$pid_edited" != "$pid_before" ]] || fail "code edit did not change patch-id"

rc=0
bash "$script" --repo "$repo" --base main --compare "$pid_before" >"$tmp_dir/out" 2>"$tmp_dir/err" || rc=$?
[[ "$rc" == 1 ]] || fail "--compare mismatch expected exit 1, got $rc"
[[ "$(cat "$tmp_dir/out")" == "$pid_edited" ]] || fail "--compare mismatch should still print new patch-id"
grep -q "MISMATCH" "$tmp_dir/err" || fail "--compare mismatch missing stderr diagnostic"

git -C "$repo" switch --quiet -c empty-branch main
rc=0
bash "$script" --repo "$repo" --base main --head empty-branch >/dev/null 2>"$tmp_dir/err" || rc=$?
[[ "$rc" == 2 ]] || fail "empty diff expected exit 2, got $rc"
grep -q "empty diff" "$tmp_dir/err" || fail "empty diff missing diagnostic: $(cat "$tmp_dir/err")"

printf 'temp\n' >"$repo/temp.txt"
git -C "$repo" add temp.txt
git -C "$repo" commit --quiet -m "add temp"
git -C "$repo" rm --quiet temp.txt
git -C "$repo" commit --quiet -m "revert temp"
rc=0
bash "$script" --repo "$repo" --base main --head empty-branch >/dev/null 2>"$tmp_dir/err" || rc=$?
[[ "$rc" == 2 ]] || fail "net-zero diff expected exit 2, got $rc"
grep -q "empty diff" "$tmp_dir/err" || fail "net-zero diff missing diagnostic"

rc=0
bash "$script" --repo "$repo" --base no-such-ref --head issue-42 >/dev/null 2>"$tmp_dir/err" || rc=$?
[[ "$rc" == 2 ]] || fail "bad base ref expected exit 2, got $rc"
grep -q "cannot resolve base ref" "$tmp_dir/err" || fail "bad base ref missing diagnostic"

rc=0
bash "$script" --repo "$repo" --base main --head no-such-head >/dev/null 2>"$tmp_dir/err" || rc=$?
[[ "$rc" == 2 ]] || fail "bad head ref expected exit 2, got $rc"
grep -q "cannot resolve head ref" "$tmp_dir/err" || fail "bad head ref missing diagnostic"

rc=0
bash "$script" --repo "$repo" --base main --head issue-42 --compare not-hex >/dev/null 2>"$tmp_dir/err" || rc=$?
[[ "$rc" == 2 ]] || fail "bad --compare expected exit 2, got $rc"

mkdir -p "$tmp_dir/not-a-repo"
rc=0
bash "$script" --repo "$tmp_dir/not-a-repo" --base main >/dev/null 2>"$tmp_dir/err" || rc=$?
[[ "$rc" == 2 ]] || fail "non-git repo expected exit 2, got $rc"

bash "$script" --help >"$tmp_dir/help" 2>"$tmp_dir/err" ||
  fail "--help exited non-zero: $(cat "$tmp_dir/err")"
grep -q -- "--template" "$tmp_dir/help" || fail "--help missing --template"
grep -q -- "Exit codes:" "$tmp_dir/help" || fail "--help missing exit codes"

template_file="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/assets/verdict.template.md"
(cd "$tmp_dir/not-a-repo" && bash "$script" --template) >"$tmp_dir/tpl1" 2>"$tmp_dir/err" ||
  fail "--template failed outside git repo: $(cat "$tmp_dir/err")"
(cd "$tmp_dir/not-a-repo" && bash "$script" --template) >"$tmp_dir/tpl2" 2>"$tmp_dir/err" ||
  fail "--template second run failed: $(cat "$tmp_dir/err")"
diff -u "$template_file" "$tmp_dir/tpl1" || fail "--template output differs from assets/verdict.template.md"
diff -u "$tmp_dir/tpl1" "$tmp_dir/tpl2" || fail "--template output not idempotent"

rc=0
bash "$script" --template --base main >/dev/null 2>"$tmp_dir/err" || rc=$?
[[ "$rc" == 2 ]] || fail "--template with --base expected exit 2, got $rc"
grep -q "cannot be combined" "$tmp_dir/err" || fail "--template conflict missing diagnostic"

echo "[OK] patch-id.sh"
