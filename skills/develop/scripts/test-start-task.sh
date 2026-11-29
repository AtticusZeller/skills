#!/usr/bin/env bash
# Regression test for start-task.sh against a local origin and a fake gh that stores issue bodies as files.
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
    [[ -f "$FAKE_GH/issue-$3.md" ]] || { echo "issue $3 not found" >&2; exit 1; }
    cat "$FAKE_GH/issue-$3.md"
    ;;
  "issue edit")
    [[ "$4 $6" == "-R --body-file" ]] || { echo "unexpected edit args: $*" >&2; exit 1; }
    cp "$7" "$FAKE_GH/issue-$3.md"
    ;;
  *) echo "fake gh: unsupported: $*" >&2; exit 1 ;;
esac
EOF
chmod +x "$tmp_dir/bin/gh"
export PATH="$tmp_dir/bin:$PATH"

edits() { grep -c '^issue edit' "$FAKE_GH/calls" 2>/dev/null || true; }
run() { (cd "$repo" && bash "$script" "$@") >"$tmp_dir/out" 2>"$tmp_dir/err"; }
expect_line() { grep -qxF -- "$2" "$FAKE_GH/issue-$1.md" || fail "issue $1 lacks line: $2"; }

git init --quiet --bare -b main "$tmp_dir/origin.git"
repo="$HOME/dev/demo"
git clone --quiet "$tmp_dir/origin.git" "$repo" 2>/dev/null
git -C "$repo" commit --quiet --allow-empty -m c1
c1="$(git -C "$repo" rev-parse HEAD)"
git -C "$repo" commit --quiet --allow-empty -m c2
c2="$(git -C "$repo" rev-parse HEAD)"
git -C "$repo" push --quiet origin main
git -C "$repo" remote set-head origin --auto >/dev/null

# Create: no workspace block yet; defaults come from origin and the issue number.
printf '## Background\n\nSomething to build.\n' >"$FAKE_GH/issue-7.md"
run 7 || fail "create: $(cat "$tmp_dir/err")"
wt="$HOME/worktrees/demo/issue-7"
[[ "$(git -C "$wt" rev-parse HEAD)" == "$c2" ]] || fail "create: worktree not at origin/main"
[[ "$(git -C "$wt" branch --show-current)" == issue-7 ]] || fail "create: wrong branch"
expect_line 7 '## Background'
expect_line 7 '## Workspace'
expect_line 7 '- base: `main`'
expect_line 7 "- start: \`$c2\`"
expect_line 7 '- branch: `issue-7`'
expect_line 7 '- worktree: `~/worktrees/demo/issue-7`'
grep -qxF "worktree=$wt" "$tmp_dir/out" || fail "create: summary line missing"
[[ "$(edits)" == 1 ]] || fail "create: expected one issue edit"

# Rerun from the main checkout and from inside the worktree: no edit, no new worktree.
before_body="$(cat "$FAKE_GH/issue-7.md")"
before_trees="$(git -C "$repo" worktree list --porcelain)"
run 7 || fail "rerun: $(cat "$tmp_dir/err")"
(cd "$wt" && bash "$script" 7) >/dev/null 2>"$tmp_dir/err" || fail "rerun in worktree: $(cat "$tmp_dir/err")"
[[ "$(edits)" == 1 ]] || fail "rerun: issue was edited again"
[[ "$before_body" == "$(cat "$FAKE_GH/issue-7.md")" ]] || fail "rerun: issue body changed"
[[ "$before_trees" == "$(git -C "$repo" worktree list --porcelain)" ]] || fail "rerun: worktrees changed"

# Custom directory, start commit and branch from an existing block; CRLF body as the web UI saves it.
printf '## Plan\r\n\r\n## Workspace\r\n\r\n<!-- workspace -->\r\n- base: `main`\r\n- start: `%s`\r\n- branch: `fix-thing`\r\n- worktree:\r\n<!-- /workspace -->\r\n\r\nTrailing text.\r\n' \
  "${c1:0:7}" >"$FAKE_GH/issue-8.md"
custom="$tmp_dir/elsewhere/fix-thing"
run 8 --dir "$custom" || fail "custom dir: $(cat "$tmp_dir/err")"
[[ "$(git -C "$custom" rev-parse HEAD)" == "$c1" ]] || fail "custom dir: worktree not at recorded start"
[[ "$(git -C "$custom" branch --show-current)" == fix-thing ]] || fail "custom dir: wrong branch"
expect_line 8 "- start: \`$c1\`"
expect_line 8 '- branch: `fix-thing`'
expect_line 8 "- worktree: \`$custom\`"
expect_line 8 'Trailing text.'
[[ "$(grep -c '^<!-- workspace -->$' "$FAKE_GH/issue-8.md")" == 1 ]] || fail "custom dir: block duplicated"
[[ ! -e "$HOME/worktrees/demo/fix-thing" ]] || fail "custom dir: default path was used"
[[ "$(edits)" == 2 ]] || fail "custom dir: expected one more edit"
run 8 || fail "custom dir rerun without --dir: $(cat "$tmp_dir/err")"
[[ "$(edits)" == 2 ]] || fail "custom dir rerun: issue was edited again"

# Missing start commit: fail before creating anything or touching the issue.
printf '<!-- workspace -->\n- start: `0123456789abcdef0123456789abcdef01234567`\n<!-- /workspace -->\n' \
  >"$FAKE_GH/issue-9.md"
if run 9; then fail "missing start: succeeded"; fi
grep -q 'does not exist' "$tmp_dir/err" || fail "missing start: unclear error: $(cat "$tmp_dir/err")"
[[ ! -e "$HOME/worktrees/demo/issue-9" ]] || fail "missing start: worktree created"
[[ "$(edits)" == 2 ]] || fail "missing start: issue edited"

# Existing branch that does not contain the recorded start commit: refuse.
printf '<!-- workspace -->\n- start: `%s`\n- branch: `fix-thing`\n<!-- /workspace -->\n' "$c2" >"$FAKE_GH/issue-11.md"
if run 11 --dir "$tmp_dir/other"; then fail "foreign branch: succeeded"; fi
grep -q 'does not contain start commit' "$tmp_dir/err" || fail "foreign branch: unclear error"
[[ ! -e "$tmp_dir/other" ]] || fail "foreign branch: worktree created"

# Unpaired markers: refuse rather than guess where the block ends.
printf '<!-- workspace -->\n- branch: `x`\n' >"$FAKE_GH/issue-12.md"
if run 12; then fail "unpaired marker: succeeded"; fi
grep -q 'at most one' "$tmp_dir/err" || fail "unpaired marker: unclear error"

# Resume: another machine already pushed the work branch; check it out instead of branching anew.
other="$tmp_dir/other-clone"
git clone --quiet "$tmp_dir/origin.git" "$other" 2>/dev/null
git -C "$other" switch --quiet -c issue-10
git -C "$other" commit --quiet --allow-empty -m wip
wip="$(git -C "$other" rev-parse HEAD)"
git -C "$other" push --quiet origin issue-10
printf 'Resume me.\n' >"$FAKE_GH/issue-10.md"
run 10 || fail "resume: $(cat "$tmp_dir/err")"
wt10="$HOME/worktrees/demo/issue-10"
[[ "$(git -C "$wt10" rev-parse HEAD)" == "$wip" ]] || fail "resume: worktree not at the pushed branch"
[[ "$(git -C "$wt10" rev-parse --abbrev-ref '@{upstream}')" == origin/issue-10 ]] || fail "resume: no upstream"
expect_line 10 "- start: \`$c2\`"

echo "[OK] start-task.sh"
