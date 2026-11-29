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

spaced="$tmp_dir/spaced"
mkdir -p "$spaced/docs"
touch "$spaced/docs/Method A-spec.md" "$spaced/docs/experiments.md"
printf '  Method A-spec.md   # method spec\nexperiments.md# records\n' >"$tmp_dir/spaced-allowlist"
run_check --allowlist "$tmp_dir/spaced-allowlist" "$spaced/docs"
expect_status 0 'patterns keep inner spaces and split on #'
touch "$spaced/docs/other.md"
run_check --allowlist "$tmp_dir/spaced-allowlist" "$spaced/docs"
expect_status 1 'spaced allowlist still rejects other files'
expect_err '  Method A-spec.md' 'spaced pattern printed whole'
expect_err 'records' 'description after # without a space'

idx="$tmp_dir/index"
mkdir -p "$idx/docs/m"
git -C "$idx" -c init.defaultBranch=main init -q
printf '%s\n' '*/*-spec.md # method spec' >"$idx/docs/.docs-allowlist"
touch "$idx/docs/m/a-spec.md" "$idx/docs/foo.md"
git -C "$idx" add docs
cd "$idx"

run_check --staged
expect_status 1 'staged mode rejects a staged violation'
expect_err 'docs/foo.md' 'staged violation listed'
expect_err ':docs/.docs-allowlist' 'staged mode names the index allowlist'

mv docs/foo.md "$tmp_dir/foo.md"
run_check --staged
expect_status 1 'staged violation removed from the working tree still fails'
run_check
expect_status 0 'scan mode reads the working tree'
mv "$tmp_dir/foo.md" docs/foo.md

printf '%s\n' 'foo.md' >>docs/.docs-allowlist
run_check
expect_status 0 'scan mode uses the working-tree allowlist'
run_check --staged
expect_status 1 'staged mode ignores an unstaged allowlist edit'

git rm -q --cached docs/foo.md
git checkout -q -- docs/.docs-allowlist
run_check --staged
expect_status 0 'staged mode ignores untracked working-tree files'
[[ $out == *'1 file(s)'* ]] || fail 'staged mode counts only staged files'

printf 'not an index' >"$tmp_dir/bad-index"
GIT_INDEX_FILE="$tmp_dir/bad-index" run_check --staged
expect_status 2 'staged enumeration failure is a setup error'
expect_err 'cannot list staged files' 'staged enumeration failure message'
GIT_INDEX_FILE="$tmp_dir/bad-index" run_check
expect_status 2 'scan enumeration failure is a setup error'
expect_err 'cannot list files' 'scan enumeration failure message'

git rm -q --cached docs/.docs-allowlist
run_check --staged
expect_status 2 'unstaged allowlist is a setup error'
expect_err 'allowlist not staged' 'unstaged allowlist message'

run_check --staged --allowlist "$tmp_dir/external-allowlist"
expect_status 2 'staged mode rejects --allowlist'
cd - >/dev/null

run_check --staged "$plain/docs"
expect_status 2 'staged mode outside git is a setup error'
expect_err 'needs a git work tree' 'staged outside git message'

printf '[PASS] check-docs scan and staged modes, allowlist parsing, git ignores and setup errors\n'
