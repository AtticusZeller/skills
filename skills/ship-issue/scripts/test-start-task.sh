#!/usr/bin/env bash
set -euo pipefail

script="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/start-task.sh"
tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT

fail() {
  printf '[FAIL] %s\n' "$*" >&2
  exit 1
}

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
    [[ "$4" == -R ]] || { echo "issue view without -R: $*" >&2; exit 1; }
    file="$FAKE_GH/${5//\//_}-$3.exists"
    [[ -f "$file" ]] || { echo "issue $5#$3 not found" >&2; exit 1; }
    if [[ -s "$file" ]]; then
      cat "$file"
    else
      echo "feat: implement issue $3"
    fi
    ;;
  "issue edit")
    echo "FORBIDDEN: start-task.sh must never call gh issue edit" >&2
    exit 99
    ;;
  *)
    echo "fake gh: unsupported: $*" >&2
    exit 1
    ;;
esac
EOF
chmod +x "$tmp_dir/bin/gh"
export PATH="$tmp_dir/bin:$PATH"

touch_issue() {
  local num="$1"
  local repo_key="${2:-acme_demo}"
  local title="${3:-}"
  if [[ -n "$title" ]]; then
    printf '%s\n' "$title" >"$FAKE_GH/${repo_key}-${num}.exists"
  else
    : >"$FAKE_GH/${repo_key}-${num}.exists"
  fi
}

run() {
  (cd "$repo" && bash "$script" "$@") >"$tmp_dir/out" 2>"$tmp_dir/err"
}

expect_kv() {
  local label="$1" kv="$2"
  grep -qxF -- "$kv" "$tmp_dir/out" ||
    fail "$label: expected '$kv', got:\n$(cat "$tmp_dir/out")"
}

expect_fail() {
  local label="$1" pattern="$2"
  shift 2
  if run "$@"; then
    fail "$label: unexpectedly succeeded"
  fi
  grep -q -- "$pattern" "$tmp_dir/err" ||
    fail "$label: unexpected error: $(cat "$tmp_dir/err")"
}

remotes="$tmp_dir/remotes"
mkdir -p "$remotes/acme" "$remotes/me"
git init --quiet --bare -b main "$remotes/acme/demo.git"
repo="$HOME/dev/demo"
git clone --quiet "$remotes/acme/demo.git" "$repo" 2>/dev/null
git -C "$repo" commit --quiet --allow-empty -m c1
c1="$(git -C "$repo" rev-parse HEAD)"
git -C "$repo" branch release "$c1"
git -C "$repo" commit --quiet --allow-empty -m c2
c2="$(git -C "$repo" rev-parse HEAD)"
git -C "$repo" push --quiet origin main release
git -C "$repo" remote set-head origin --auto >/dev/null

touch_issue 7
run 7 || fail "create: $(cat "$tmp_dir/err")"
wt="$HOME/worktrees/demo/issue-7"
[[ "$(git -C "$wt" rev-parse HEAD)" == "$c2" ]] || fail "create: HEAD mismatch"
[[ "$(git -C "$wt" branch --show-current)" == issue-7 ]] || fail "create: branch mismatch"
expect_kv "create" "repo=acme/demo"
expect_kv "create" "remote=origin"
expect_kv "create" "base=main"
expect_kv "create" "merge_base=$c2"
expect_kv "create" "branch=issue-7"
expect_kv "create" "worktree=$wt"

before_trees="$(git -C "$repo" worktree list --porcelain)"
run 7 || fail "rerun from repo: $(cat "$tmp_dir/err")"
(cd "$wt" && bash "$script" 7) >"$tmp_dir/out" 2>"$tmp_dir/err" ||
  fail "rerun inside worktree: $(cat "$tmp_dir/err")"
expect_kv "rerun inside worktree" "worktree=$wt"
[[ "$before_trees" == "$(git -C "$repo" worktree list --porcelain)" ]] ||
  fail "rerun: worktrees mutated"

touch_issue 8
custom="$tmp_dir/elsewhere/custom-8"
run 8 --dir "$custom" --base release || fail "custom dir/base: $(cat "$tmp_dir/err")"
[[ "$(git -C "$custom" rev-parse HEAD)" == "$c1" ]] || fail "custom base: HEAD mismatch"
[[ "$(git -C "$custom" branch --show-current)" == issue-8 ]] || fail "custom dir: branch mismatch"
expect_kv "custom dir/base" "base=release"
expect_kv "custom dir/base" "merge_base=$c1"
expect_kv "custom dir/base" "worktree=$custom"
[[ ! -e "$HOME/worktrees/demo/issue-8" ]] || fail "custom dir: default path created"

expect_fail "already checked out elsewhere" "already checked out at $custom" 8

other="$tmp_dir/other-clone"
git clone --quiet "$remotes/acme/demo.git" "$other" 2>/dev/null
git -C "$other" switch --quiet -c issue-10
git -C "$other" commit --quiet --allow-empty -m wip
wip="$(git -C "$other" rev-parse HEAD)"
git -C "$other" push --quiet origin issue-10
touch_issue 10
run 10 || fail "resume remote branch: $(cat "$tmp_dir/err")"
wt10="$HOME/worktrees/demo/issue-10"
[[ "$(git -C "$wt10" rev-parse HEAD)" == "$wip" ]] || fail "resume: wrong HEAD"
[[ "$(git -C "$wt10" rev-parse --abbrev-ref '@{upstream}')" == origin/issue-10 ]] ||
  fail "resume: missing upstream"
expect_kv "resume" "merge_base=$c2"

git -C "$other" commit --quiet --allow-empty -m remote-ahead
git -C "$other" push --quiet origin issue-10
local_head="$(git -C "$wt10" rev-parse HEAD)"
expect_fail "strictly behind remote" "0 ahead and 1 behind origin/issue-10" 10
[[ "$(git -C "$wt10" rev-parse HEAD)" == "$local_head" ]] || fail "behind: local branch moved"

git -C "$wt10" commit --quiet --allow-empty -m local-diverged
local_head="$(git -C "$wt10" rev-parse HEAD)"
expect_fail "diverged from remote" "1 ahead and 1 behind origin/issue-10" 10
[[ "$(git -C "$wt10" rev-parse HEAD)" == "$local_head" ]] || fail "diverged: local branch moved"

git -C "$wt10" reset --quiet --hard origin/issue-10
git -C "$wt10" commit --quiet --allow-empty -m local-ahead-only
run 10 || fail "local ahead of remote should pass: $(cat "$tmp_dir/err")"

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
git -C "$fork" branch upstream/main "$c1"

repo="$fork"
touch_issue 20
run 20 --repo acme/demo || fail "fork upstream issue: $(cat "$tmp_dir/err")"
expect_kv "fork upstream issue" "remote=upstream"
expect_kv "fork upstream issue" "merge_base=$c3"
[[ "$(git -C "$HOME/worktrees/demo/issue-20" rev-parse HEAD)" == "$c3" ]] ||
  fail "fork upstream issue: shadowed or stale base used"

touch_issue 21 me_demo
run 21 --repo me/demo || fail "fork own issue: $(cat "$tmp_dir/err")"
expect_kv "fork own issue" "remote=origin"
expect_kv "fork own issue" "merge_base=$fork_main"

touch_issue 22 other_thing
expect_fail "no matching remote" "no remote of this checkout points to other/thing" 22 --repo other/thing
touch_issue 23
expect_fail "missing base branch" "does not exist locally after fetch" 23 --repo acme/demo --base nonexistent
expect_fail "control char dir" "control character" 23 --repo acme/demo --dir "$tmp_dir/bad"$'\t'"dir"
expect_fail "non-numeric issue" "issue number is required" not-a-number

mkdir -p "$tmp_dir/plain-dir"
expect_fail "existing non-worktree dir" "not a worktree" 23 --repo acme/demo --dir "$tmp_dir/plain-dir"
expect_fail "wrong branch in existing worktree" "expected 'issue-23'" 23 --repo acme/demo --dir "$HOME/worktrees/demo/issue-20"

edit_calls="$(grep -c '^issue edit' "$FAKE_GH/calls" 2>/dev/null || true)"
[[ "$edit_calls" == 0 ]] || fail "gh issue edit was called $edit_calls times"

bash "$script" --help >"$tmp_dir/help" 2>"$tmp_dir/err" ||
  fail "--help exited non-zero: $(cat "$tmp_dir/err")"
grep -q -- "--template" "$tmp_dir/help" || fail "--help missing --template"
grep -q -- "merge_base" "$tmp_dir/help" || fail "--help missing output metadata"

template_file="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/assets/pr.template.md"
(cd "$tmp_dir" && bash "$script" --template) >"$tmp_dir/tpl1" 2>"$tmp_dir/err" ||
  fail "--template failed outside git repo: $(cat "$tmp_dir/err")"
(cd "$tmp_dir" && bash "$script" --template) >"$tmp_dir/tpl2" 2>"$tmp_dir/err" ||
  fail "--template second run failed: $(cat "$tmp_dir/err")"
diff -u "$template_file" "$tmp_dir/tpl1" || fail "--template output differs from assets/pr.template.md"
diff -u "$tmp_dir/tpl1" "$tmp_dir/tpl2" || fail "--template output not idempotent"

expect_fail "--template with issue number" "cannot be combined" --template 7

touch_issue 24 acme_demo "[RFC] Unified simulation boundary"
expect_fail "RFC issue rejected" "has an \[RFC\] title" 24 --repo acme/demo
touch_issue 25 acme_demo "[rfc / Roadmap] Q3 architecture"
expect_fail "RFC topic issue rejected" "has an \[RFC\] title" 25 --repo acme/demo

echo "[OK] start-task.sh"
