#!/usr/bin/env bash
set -euo pipefail
script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
checker="${script_dir}/check-docs.sh"
tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT

fail() {
  printf '[FAIL] %s\n' "$1" >&2
  printf -- '--- stdout\n%s\n--- stderr\n%s\n' "$out" "$err" >&2
  exit 1
}

out=''
err=''
status=0
run_check() {
  set +e
  out="$(bash "$checker" "$@" 2>"$tmp_dir/stderr")"
  status=$?
  set -e
  err="$(cat "$tmp_dir/stderr")"
}

expect_status() {
  [[ $status -eq $1 ]] || fail "$2: expected exit $1, got $status"
}

expect_err() {
  [[ $err == *"$1"* ]] || fail "$2: stderr lacks: $1"
}

repo="$tmp_dir/repo"
mkdir -p "$repo/docs/method-a/figures" "$repo/docs/method-a/notes"
git -C "$repo" -c init.defaultBranch=main init -q
cat >"$repo/docs/.docs-allowlist" <<'EOF'
# Repository documentation allowlist

*/*-spec.md          # method spec: formulas, reproduction choices
*/experiments.md     # experiment records and attributed conclusions
**/figures/*.png     # figures referenced by specs or records
AGENTS.md
EOF
touch "$repo/docs/AGENTS.md" \
  "$repo/docs/method-a/rlt-spec.md" \
  "$repo/docs/method-a/experiments.md" \
  "$repo/docs/method-a/figures/curve.png"
git -C "$repo" add docs/AGENTS.md docs/method-a/rlt-spec.md

cd "$repo"
run_check
expect_status 0 'allowed files pass'
[[ $out == *'4 file(s)'* ]] || fail 'pass reports checked count without the allowlist itself'
cd - >/dev/null

touch "$repo/docs/foo.md" "$repo/docs/method-a/plan.md" "$repo/docs/method-a/notes/x-spec.md"
run_check "$repo/docs"
expect_status 1 'disallowed files fail'
expect_err "$repo/docs/foo.md" 'violation lists docs/foo.md'
expect_err "$repo/docs/method-a/plan.md" 'violation lists plan.md'
expect_err "$repo/docs/method-a/notes/x-spec.md" 'single * does not cross directories'
expect_err '*/*-spec.md' 'violation lists allowed patterns'
expect_err 'method spec: formulas, reproduction choices' 'violation lists pattern descriptions'
for allowed in AGENTS.md method-a/rlt-spec.md method-a/experiments.md method-a/figures/curve.png; do
  [[ $err != *"$repo/docs/$allowed"* ]] || fail "allowed file reported: $allowed"
done

printf 'docs/foo.md\ndocs/method-a/plan.md\ndocs/method-a/notes/\n' >"$repo/.gitignore"
run_check "$repo/docs"
expect_status 0 'git-ignored files are skipped'

rm "$repo/docs/.docs-allowlist"
run_check "$repo/docs"
expect_status 2 'missing allowlist is a setup error'
expect_err 'allowlist not found' 'missing allowlist message'
expect_err 'references/check-docs.md' 'missing allowlist points to the format'

plain="$tmp_dir/plain"
mkdir -p "$plain/docs/sub"
touch "$plain/docs/sub/experiments.md" "$plain/docs/sub/log.md"
printf '%s\n' '*/experiments.md' >"$tmp_dir/external-allowlist"
run_check --allowlist "$tmp_dir/external-allowlist" "$plain/docs"
expect_status 1 'external allowlist outside git'
expect_err "$plain/docs/sub/log.md" 'non-git listing reports log.md'
[[ $err != *"$plain/docs/sub/experiments.md"* ]] || fail 'non-git listing allows experiments.md'

run_check "$tmp_dir/missing-docs"
expect_status 2 'missing docs directory is a setup error'
expect_err 'docs directory not found' 'missing docs directory message'

printf '[PASS] check-docs pass, violations, allowlist format, git ignores and setup errors\n'
