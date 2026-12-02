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
expect_err 'init-docs-check.sh --print allowlist' 'missing allowlist points to the starter helper'
expect_err '*/*-spec.md' 'missing allowlist hint matches starter allowlist layout'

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

cd "$plain"
run_check --staged docs
expect_status 2 'staged mode outside git is a setup error'
expect_err 'needs a git work tree' 'staged outside git message'
cd - >/dev/null

swap="$tmp_dir/swap"
mkdir -p "$swap/docs" "$swap/alt"
git -C "$swap" -c init.defaultBranch=main init -q
printf '%s\n' '*-spec.md' >"$swap/docs/.docs-allowlist"
printf '%s\n' '*-spec.md' >"$swap/alt/.docs-allowlist"
touch "$swap/docs/foo.md" "$swap/alt/ok-spec.md"
git -C "$swap" add docs alt
mv "$swap/docs" "$swap/docs-moved"
ln -s alt "$swap/docs"
cd "$swap"
run_check --staged docs
expect_status 1 'staged mode ignores a working-tree symlink swap'
expect_err 'docs/foo.md' 'symlink swap still reports the staged violation'
expect_err ':docs/.docs-allowlist' 'symlink swap reads the staged docs allowlist'
cd alt
run_check --staged ../docs
expect_status 1 'staged mode resolves DOCS_DIR relative to the current directory'
cd "$swap"
rm docs
rm -rf alt
run_check --staged alt
expect_status 0 'staged mode needs no working-tree directory'
[[ $out == *'1 file(s)'* ]] || fail 'missing working-tree directory still checks the staged files'
run_check --staged ../outside
expect_status 2 'staged DOCS_DIR outside the repository is a setup error'
cd "$tmp_dir"

nl="$tmp_dir/newline"
nl_dir=$'docs\n2026'
mkdir -p "$nl/docs" "$nl/$nl_dir"
git -C "$nl" -c init.defaultBranch=main init -q
printf '%s\n' '*-spec.md' >"$nl/docs/.docs-allowlist"
printf '%s\n' '*-spec.md' >"$nl/$nl_dir/.docs-allowlist"
touch "$nl/docs/a-spec.md" "$nl/$nl_dir/foo.md"
git -C "$nl" add docs "$nl_dir"
cd "$nl"
run_check --staged "$nl_dir"
expect_status 2 'staged DOCS_DIR with a newline is rejected, not checked as another directory'
expect_err 'control characters' 'newline DOCS_DIR message'
run_check "$nl_dir"
expect_status 2 'scan DOCS_DIR with a newline is rejected'
run_check --allowlist $'rules\nx' docs
expect_status 2 'allowlist path with a newline is rejected'
cd "$tmp_dir"

dash="$tmp_dir/dash"
mkdir -p "$dash/docs"
touch "$dash/docs/a-spec.md"
printf '%s\n' '*-spec.md' >"$dash/-rules"
cd "$dash"
run_check --allowlist -rules docs
expect_status 0 'allowlist path starting with - is read as a file'
TMPDIR="$tmp_dir/no-such-dir" run_check --allowlist -rules docs
expect_status 2 'temporary directory failure is a setup error'
expect_err 'cannot create a temporary directory' 'temporary directory failure message'
cd - >/dev/null

printf '[PASS] check-docs scan and staged modes, allowlist parsing, git ignores and setup errors\n'

init_helper="${script_dir}/init-docs-check.sh"
assets_dir="${script_dir}/../assets"
[[ -x $init_helper ]] || fail 'init-docs-check.sh must be executable'

run_init() {
  set +e
  bash "$init_helper" "$@" >"$tmp_dir/init-stdout" 2>"$tmp_dir/stderr"
  status=$?
  set -e
  out="$(cat "$tmp_dir/init-stdout")"
  err="$(cat "$tmp_dir/stderr")"
}

run_init --help
expect_status 0 'init-docs-check --help exits 0'
[[ $out == *'--print'* && $out == *'--install-allowlist'* && $out == *'--force'* ]] ||
  fail 'init-docs-check --help lists all options'

asset_pairs=(
  'allowlist:docs-allowlist.template'
  'pre-commit:pre-commit-hook.template.yaml'
  'github-actions:github-actions.template.yml'
  'spec:spec.template.md'
  'experiments:experiments.template.md'
)

expected_assets=()
for pair in "${asset_pairs[@]}"; do
  name="${pair%%:*}"
  asset="${pair#*:}"
  expected_assets+=("$asset")
  [[ -f $assets_dir/$asset ]] || fail "missing asset template: $asset"
  run_init --print "$name"
  expect_status 0 "init-docs-check --print $name exits 0"
  [[ -z $err ]] || fail "init-docs-check --print $name wrote to stderr"
  cmp -s "$assets_dir/$asset" "$tmp_dir/init-stdout" ||
    fail "init-docs-check --print $name output does not match assets/$asset byte-for-byte"
done

actual_assets="$(find "$assets_dir" -maxdepth 1 -type f -exec basename {} \; | LC_ALL=C sort)"
tested_assets="$(printf '%s\n' "${expected_assets[@]}" | LC_ALL=C sort)"
[[ $actual_assets == "$tested_assets" ]] ||
  fail "assets/ inventory mismatch (actual: $actual_assets; tested: $tested_assets)"

init_docs="$tmp_dir/init-repo/docs"
run_init --install-allowlist "$init_docs"
expect_status 0 'init-docs-check --install-allowlist creates docs dir and allowlist'
cmp -s "$assets_dir/docs-allowlist.template" "$init_docs/.docs-allowlist" ||
  fail 'installed .docs-allowlist does not match assets/docs-allowlist.template'

mkdir -p "$init_docs/method-a/figures"
touch "$init_docs/AGENTS.md" \
  "$init_docs/method-a/rlt-spec.md" \
  "$init_docs/method-a/experiments.md" \
  "$init_docs/method-a/figures/curve.png"
run_check "$init_docs"
expect_status 0 'starter allowlist installed by init-docs-check allows standard doc layout'
touch "$init_docs/notes.md"
run_check "$init_docs"
expect_status 1 'starter allowlist installed by init-docs-check rejects unallowlisted file'

printf 'custom-only.md       # custom rule\n' >"$tmp_dir/custom-allowlist"
cp "$tmp_dir/custom-allowlist" "$init_docs/.docs-allowlist"
run_init --install-allowlist "$init_docs"
expect_status 0 'init-docs-check --install-allowlist is idempotent on rerun'
[[ $out == *'kept existing'* ]] || fail 'idempotent rerun reports keeping existing allowlist'
cmp -s "$tmp_dir/custom-allowlist" "$init_docs/.docs-allowlist" ||
  fail 'idempotent rerun overwrote existing .docs-allowlist'

run_init --install-allowlist "$init_docs" --force
expect_status 0 'init-docs-check --install-allowlist --force overwrites existing allowlist'
cmp -s "$assets_dir/docs-allowlist.template" "$init_docs/.docs-allowlist" ||
  fail '--force did not restore exact assets/docs-allowlist.template'

cp "$tmp_dir/custom-allowlist" "$init_docs/.docs-allowlist"
run_init --force --install-allowlist "$init_docs/"
expect_status 0 'init-docs-check --force before --install-allowlist with trailing slash succeeds'
cmp -s "$assets_dir/docs-allowlist.template" "$init_docs/.docs-allowlist" ||
  fail '--force before --install-allowlist did not restore exact template'

run_init
expect_status 2 'init-docs-check with no args is a usage error'
run_init --print unknown-tpl
expect_status 2 'init-docs-check --print unknown template is a usage error'
expect_err 'unknown template' 'unknown template error message'
run_init --print
expect_status 2 'init-docs-check --print without name is a usage error'
run_init --install-allowlist --force
expect_status 2 'init-docs-check --install-allowlist with flag as dir is a usage error'
run_init --print allowlist --install-allowlist "$init_docs"
expect_status 2 'combining --print and --install-allowlist is a usage error'
run_init --print allowlist --force
expect_status 2 'combining --print and --force is a usage error'

touch "$tmp_dir/not-a-dir"
run_init --install-allowlist "$tmp_dir/not-a-dir"
expect_status 2 'init-docs-check rejects existing non-directory target'
expect_err 'not a directory' 'non-directory error message'

run_init --install-allowlist $'docs\nbad'
expect_status 2 'init-docs-check rejects control characters in DOCS_DIR'
expect_err 'control characters' 'control character error message'

printf '[PASS] init-docs-check template fidelity, idempotent install, --force, and error handling\n'
