#!/usr/bin/env bash
# Regression test for start-task.sh against local bare remotes and a fake gh that stores issue bodies as files.
# Issue bodies contain literal backticks.
# shellcheck disable=SC2016
set -euo pipefail

script="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/start-task.sh"
tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT
fail() { printf '[FAIL] %s\n' "$*" >&2; exit 1; }

export HOME="$tmp_dir/home"
export GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.invalid
export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.invalid
mkdir -p "$HOME"

# Issues live at $FAKE_GH/<owner>_<name>-<n>.md. A <file>.mutate file makes the
# first read of that issue append a line afterwards, like a human editing concurrently.
export FAKE_GH="$tmp_dir/gh"
mkdir -p "$FAKE_GH" "$tmp_dir/bin"
cat >"$tmp_dir/bin/gh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
printf '%s\n' "$*" >>"$FAKE_GH/calls"
case "$1 $2" in
  "repo view")
    case "$*" in
      *nameWithOwner*) echo acme/demo ;;
      *defaultBranchRef*) echo main ;;
      *) exit 1 ;;
    esac
    ;;
  "issue view")
    [[ "$4" == -R ]] || { echo "issue view without -R: $*" >&2; exit 1; }
    file="$FAKE_GH/${5//\//_}-$3.md"
    [[ -f "$file" ]] || { echo "issue $5#$3 not found" >&2; exit 1; }
    cat "$file"
    if [[ -f "$file.mutate" ]]; then
      rm "$file.mutate"
      printf 'Correction added meanwhile.\n' >>"$file"
    fi
    ;;
  "issue edit")
    [[ "$4 $6" == "-R --body-file" ]] || { echo "unexpected edit args: $*" >&2; exit 1; }
    cp "$7" "$FAKE_GH/${5//\//_}-$3.md"
    ;;
  *) echo "fake gh: unsupported: $*" >&2; exit 1 ;;
esac
EOF
chmod +x "$tmp_dir/bin/gh"
export PATH="$tmp_dir/bin:$PATH"

issue_file() { printf '%s/%s-%s.md' "$FAKE_GH" "${2:-acme_demo}" "$1"; }
edits() { grep -c '^issue edit' "$FAKE_GH/calls" 2>/dev/null || true; }
run() { (cd "$repo" && bash "$script" "$@") >"$tmp_dir/out" 2>"$tmp_dir/err"; }
expect_line() { grep -qxF -- "$2" "$(issue_file "$1" "${3:-}")" || fail "issue $1 lacks line: $2"; }
expect_fail() {
  local name="$1" pattern="$2"
  shift 2
  if run "$@"; then fail "$name: succeeded"; fi
  grep -q -- "$pattern" "$tmp_dir/err" || fail "$name: unclear error: $(cat "$tmp_dir/err")"
}

remotes="$tmp_dir/remotes"
mkdir -p "$remotes/acme" "$remotes/me"
git init --quiet --bare -b main "$remotes/acme/demo.git"
repo="$HOME/dev/demo"
git clone --quiet "$remotes/acme/demo.git" "$repo" 2>/dev/null
git -C "$repo" commit --quiet --allow-empty -m c1
c1="$(git -C "$repo" rev-parse HEAD)"
git -C "$repo" commit --quiet --allow-empty -m c2
c2="$(git -C "$repo" rev-parse HEAD)"
git -C "$repo" push --quiet origin main
git -C "$repo" remote set-head origin --auto >/dev/null

# Create: no workspace block yet; defaults come from origin and the issue number.
printf '## Background\n\nSomething to build.\n' >"$(issue_file 7)"
run 7 || fail "create: $(cat "$tmp_dir/err")"
wt="$HOME/worktrees/demo/issue-7"
[[ "$(git -C "$wt" rev-parse HEAD)" == "$c2" ]] || fail "create: worktree not at origin/main"
[[ "$(git -C "$wt" branch --show-current)" == issue-7 ]] || fail "create: wrong branch"
expect_line 7 '## Background'
expect_line 7 '## Workspace'
grep -qxF 'remote=origin' "$tmp_dir/out" || fail "create: wrong remote"
expect_line 7 '- base: `main`'
expect_line 7 "- start: \`$c2\`"
expect_line 7 '- branch: `issue-7`'
expect_line 7 '- worktree: `~/worktrees/demo/issue-7`'
grep -qxF "worktree=$wt" "$tmp_dir/out" || fail "create: summary line missing"
[[ "$(edits)" == 1 ]] || fail "create: expected one issue edit"

# Rerun from the main checkout and from inside the worktree: no edit, no new worktree.
before_body="$(cat "$(issue_file 7)")"
before_trees="$(git -C "$repo" worktree list --porcelain)"
run 7 || fail "rerun: $(cat "$tmp_dir/err")"
(cd "$wt" && bash "$script" 7) >/dev/null 2>"$tmp_dir/err" || fail "rerun in worktree: $(cat "$tmp_dir/err")"
[[ "$(edits)" == 1 ]] || fail "rerun: issue was edited again"
[[ "$before_body" == "$(cat "$(issue_file 7)")" ]] || fail "rerun: issue body changed"
[[ "$before_trees" == "$(git -C "$repo" worktree list --porcelain)" ]] || fail "rerun: worktrees changed"

# Custom directory, start commit and branch from an existing block; CRLF body as the web UI saves it.
printf '## Plan\r\n\r\n## Workspace\r\n\r\n<!-- workspace -->\r\n- base: `main`\r\n- start: `%s`\r\n- branch: `fix-thing`\r\n- worktree:\r\n<!-- /workspace -->\r\n\r\nTrailing text.\r\n' \
  "${c1:0:7}" >"$(issue_file 8)"
custom="$tmp_dir/elsewhere/fix-thing"
run 8 --dir "$custom" || fail "custom dir: $(cat "$tmp_dir/err")"
[[ "$(git -C "$custom" rev-parse HEAD)" == "$c1" ]] || fail "custom dir: worktree not at recorded start"
[[ "$(git -C "$custom" branch --show-current)" == fix-thing ]] || fail "custom dir: wrong branch"
expect_line 8 "- start: \`$c1\`"
expect_line 8 '- branch: `fix-thing`'
expect_line 8 "- worktree: \`$custom\`"
expect_line 8 'Trailing text.'
[[ "$(grep -c '^<!-- workspace -->$' "$(issue_file 8)")" == 1 ]] || fail "custom dir: block duplicated"
[[ ! -e "$HOME/worktrees/demo/fix-thing" ]] || fail "custom dir: default path was used"
[[ "$(edits)" == 2 ]] || fail "custom dir: expected one more edit"
run 8 || fail "custom dir rerun without --dir: $(cat "$tmp_dir/err")"
[[ "$(edits)" == 2 ]] || fail "custom dir rerun: issue was edited again"

# Rejections: each must leave the issue and the worktrees untouched.
printf '<!-- workspace -->\n- start: `0123456789abcdef0123456789abcdef01234567`\n<!-- /workspace -->\n' >"$(issue_file 9)"
printf '<!-- workspace -->\n- start: `%s`\n- branch: `fix-thing`\n<!-- /workspace -->\n' "$c2" >"$(issue_file 11)"
printf '<!-- workspace -->\n- branch: `x`\n' >"$(issue_file 12)"
printf 'Intro\n<!-- /workspace -->\nmiddle\n<!-- workspace -->\n- branch: `rev`\n## Done\nkeep me\n' >"$(issue_file 13)"
printf 'Body\n' >"$(issue_file 14)"
printf 'Issue of a repository this checkout does not track.\n' >"$(issue_file 15 other_thing)"
bodies_before="$(cat "$FAKE_GH"/*.md)"
trees_before="$(git -C "$repo" worktree list --porcelain)"
expect_fail "missing start" 'does not exist' 9
expect_fail "foreign branch" 'does not contain start commit' 11 --dir "$tmp_dir/other"
expect_fail "unpaired marker" 'at most one' 12
expect_fail "reversed markers" 'before <!-- workspace -->' 13
expect_fail "backtick path" 'cannot be recorded' 14 --dir "$tmp_dir/a\`b"
expect_fail "space path" 'cannot be recorded' 14 --dir "$tmp_dir/trailing "
expect_fail "carriage return path" 'cannot be recorded' 14 --dir "$tmp_dir/a"$'\r'"b"
expect_fail "tab path" 'cannot be recorded' 14 --dir "$tmp_dir/a"$'\t'"b"
expect_fail "no matching remote" 'no remote of this checkout points to other/thing' 15 --repo other/thing
[[ "$bodies_before" == "$(cat "$FAKE_GH"/*.md)" ]] || fail "rejections: an issue body changed"
[[ "$trees_before" == "$(git -C "$repo" worktree list --porcelain)" ]] || fail "rejections: worktrees changed"
[[ "$(edits)" == 2 ]] || fail "rejections: an issue was edited"

# Concurrent edit between the first read and the write-back: stop, keep the human's edit.
printf 'Body\n' >"$(issue_file 16)"
touch "$(issue_file 16).mutate"
expect_fail "concurrent edit" 'changed while this script ran' 16
grep -qxF 'Correction added meanwhile.' "$(issue_file 16)" || fail "concurrent edit: correction lost"
[[ "$(edits)" == 2 ]] || fail "concurrent edit: issue was overwritten"
run 16 || fail "concurrent edit rerun: $(cat "$tmp_dir/err")"
expect_line 16 'Correction added meanwhile.'
expect_line 16 '- branch: `issue-16`'

# Resume: another machine already pushed the work branch; check it out instead of branching anew.
other="$tmp_dir/other-clone"
git clone --quiet "$remotes/acme/demo.git" "$other" 2>/dev/null
git -C "$other" switch --quiet -c issue-10
git -C "$other" commit --quiet --allow-empty -m wip
wip="$(git -C "$other" rev-parse HEAD)"
git -C "$other" push --quiet origin issue-10
printf 'Resume me.\n' >"$(issue_file 10)"
run 10 || fail "resume: $(cat "$tmp_dir/err")"
wt10="$HOME/worktrees/demo/issue-10"
[[ "$(git -C "$wt10" rev-parse HEAD)" == "$wip" ]] || fail "resume: worktree not at the pushed branch"
[[ "$(git -C "$wt10" rev-parse --abbrev-ref '@{upstream}')" == origin/issue-10 ]] || fail "resume: no upstream"
expect_line 10 "- start: \`$c2\`"

# Local ahead of origin is fine; behind or diverged stops without touching the local branch.
git -C "$wt10" commit --quiet --allow-empty -m local-only
run 10 || fail "local ahead: $(cat "$tmp_dir/err")"
git -C "$other" commit --quiet --allow-empty -m remote-only
git -C "$other" push --quiet origin issue-10
local_head="$(git -C "$wt10" rev-parse HEAD)"
expect_fail "diverged" '1 ahead and 1 behind origin/issue-10' 10
[[ "$(git -C "$wt10" rev-parse HEAD)" == "$local_head" ]] || fail "diverged: local branch moved"

# Fork checkout: origin is a stale fork (me/demo), upstream is acme/demo. The base comes
# from the remote whose URL matches the issue's repository.
git clone --quiet --bare "$remotes/acme/demo.git" "$remotes/me/demo.git"
fork_main="$c2"
git -C "$repo" commit --quiet --allow-empty -m c3
c3="$(git -C "$repo" rev-parse HEAD)"
git -C "$repo" push --quiet origin main
fork="$HOME/dev/fork"
git clone --quiet "$remotes/me/demo.git" "$fork" 2>/dev/null
git -C "$fork" remote add upstream "$remotes/acme/demo.git"
git -C "$fork" fetch --quiet upstream
git -C "$fork" remote set-head upstream --auto >/dev/null
[[ "$(git -C "$fork" rev-parse origin/main)" == "$fork_main" ]] || fail "fork setup: fork is not stale"
repo="$fork"
printf 'Upstream issue.\n' >"$(issue_file 20)"
run 20 --repo acme/demo || fail "fork, upstream issue: $(cat "$tmp_dir/err")"
grep -qxF 'remote=upstream' "$tmp_dir/out" || fail "fork, upstream issue: wrong remote"
[[ "$(git -C "$HOME/worktrees/demo/issue-20" rev-parse HEAD)" == "$c3" ]] || fail "fork, upstream issue: base from the fork"
expect_line 20 "- start: \`$c3\`"
printf 'Fork issue.\n' >"$(issue_file 21 me_demo)"
run 21 --repo me/demo || fail "fork, fork issue: $(cat "$tmp_dir/err")"
grep -qxF 'remote=origin' "$tmp_dir/out" || fail "fork, fork issue: wrong remote"
[[ "$(git -C "$HOME/worktrees/demo/issue-21" rev-parse HEAD)" == "$fork_main" ]] || fail "fork, fork issue: base not from the fork"
expect_line 21 "- start: \`$fork_main\`" me_demo
[[ ! -e "$(issue_file 21)" ]] || fail "fork, fork issue: written to the upstream repository"

# A local branch named like the remote-tracking ref must not shadow it, with or without --base.
git -C "$fork" branch upstream/main "$c1"
printf 'Shadowed.\n' >"$(issue_file 23)"
printf 'Shadowed, explicit base.\n' >"$(issue_file 24)"
run 23 --repo acme/demo || fail "shadowed ref: $(cat "$tmp_dir/err")"
expect_line 23 '- base: `main`'
expect_line 23 "- start: \`$c3\`"
run 24 --repo acme/demo --base main || fail "shadowed ref, --base: $(cat "$tmp_dir/err")"
expect_line 24 "- start: \`$c3\`"

# The remote matching the repository wins over an upstream that points elsewhere.
repo="$HOME/dev/demo"
git init --quiet --bare -b main "$remotes/other/demo.git"
git -C "$repo" push --quiet "$remotes/other/demo.git" "$c1:refs/heads/main"
git -C "$repo" remote add upstream "$remotes/other/demo.git"
printf 'Own repo.\n' >"$(issue_file 22)"
run 22 || fail "matching remote: $(cat "$tmp_dir/err")"
grep -qxF 'remote=origin' "$tmp_dir/out" || fail "matching remote: wrong remote"
expect_line 22 "- start: \`$c3\`"

# No remote named origin: a work branch already pushed to the matched remote is checked out.
git -C "$other" fetch --quiet origin
git -C "$other" switch --quiet -c issue-25 origin/main
git -C "$other" commit --quiet --allow-empty -m pushed-elsewhere
pushed="$(git -C "$other" rev-parse HEAD)"
git -C "$other" push --quiet origin issue-25
repo="$HOME/dev/no-origin"
git clone --quiet --origin up "$remotes/acme/demo.git" "$repo" 2>/dev/null
printf 'Pushed already.\n' >"$(issue_file 25)"
run 25 || fail "no origin: $(cat "$tmp_dir/err")"
grep -qxF 'remote=up' "$tmp_dir/out" || fail "no origin: wrong remote"
wt25="$HOME/worktrees/demo/issue-25"
[[ "$(git -C "$wt25" rev-parse HEAD)" == "$pushed" ]] || fail "no origin: pushed work ignored"
[[ "$(git -C "$wt25" rev-parse --abbrev-ref '@{upstream}')" == up/issue-25 ]] || fail "no origin: no upstream"

echo "[OK] start-task.sh"
