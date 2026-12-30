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
    file="$FAKE_GH/${5//\//_}-$3.json"
    [[ -f "$file" ]] || { echo "issue $5#$3 not found" >&2; exit 1; }
    cat "$file"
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
  local title="${3:-feat: implement issue $num}"
  local state="${4:-OPEN}"
  local body="${5:-## Task\nImplement issue #$num}"
  local comments="${6:-[]}"
  jq -n \
    --argjson number "$num" \
    --arg title "$title" \
    --arg state "$state" \
    --arg body "$(printf '%b' "$body")" \
    --argjson comments "$comments" \
    '{number:$number, title:$title, state:$state, body:$body, comments:$comments}' \
    >"$FAKE_GH/${repo_key}-${num}.json"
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

topic=fix-archive-cleanup
topic_wt="$HOME/worktrees/demo/$topic"
run --branch "$topic" --base release || fail "topic: $(cat "$tmp_dir/err")"
expect_kv topic "branch=$topic"
expect_kv topic "worktree=$topic_wt"
[[ "$(basename "$topic_wt")" == "$topic" ]] || fail "topic: directory and branch differ"
expect_kv topic "merge_base=$c1"
[[ "$(git -C "$topic_wt" branch --show-current)" == "$topic" ]] || fail "topic: wrong branch"
[[ "$(git -C "$topic_wt" rev-parse HEAD)" == "$c1" ]] || fail "topic: wrong base"
if grep -q '^issue_' "$tmp_dir/out"; then fail "topic: unexpected Issue metadata"; fi
printf 'pending' >"$topic_wt/local.txt"
run --branch "$topic" --base release || fail "topic reuse: $(cat "$tmp_dir/err")"
[[ "$(cat "$topic_wt/local.txt")" == pending ]] || fail "topic: lost local work"
expect_fail "topic elsewhere" "already checked out" --branch "$topic" --dir "$tmp_dir/elsewhere/topic"
git -C "$repo" push --quiet origin "main:refs/heads/$topic"
expect_fail "topic behind remote" "0 ahead and 1 behind" --branch "$topic"
[[ "$(git -C "$topic_wt" rev-parse HEAD)" == "$c1" ]] || fail "topic: local branch moved"
expect_fail "assigned behind remote" "0 ahead and 1 behind" --branch "$topic" --dir "$topic_wt"
expect_fail "missing topic" "requires a value" --branch
expect_fail "empty topic" "requires a value" --branch ''
expect_fail "duplicate topic" "only once" --branch fix-a --branch fix-b
expect_fail "missing suffix" "end in -7" 7 --branch fix-archive
expect_fail "wrong suffix" "end in -7" 7 --branch fix-archive-8
expect_fail "missing Issue" "issue number" --branch fix-archive-7
expect_fail "non-English branch" "invalid branch" --branch fix-归档
expect_fail "non-English Issue branch" "invalid branch" 7 --branch fix-归档-7
expect_fail "missing type" "invalid branch" --branch archive
expect_fail "template with topic" "cannot be combined" --template --branch fix-a
expect_fail "check with topic" "cannot be combined" --branch fix-a --check "$script"
expect_fail "reserved Issue branch" "issue number" --branch issue-7
expect_fail "invalid topic" "invalid branch" --branch ../outside
expect_fail "default branch" "invalid branch" --branch main --base release
expect_fail "base branch" "not a topic" --branch fix-base --base fix-base
if grep -q '^issue ' "$FAKE_GH/calls"; then fail "topic: unexpected GitHub Issue access"; fi

git -C "$repo" push --quiet origin main:stable-trunk
git --git-dir="$remotes/acme/demo.git" symbolic-ref HEAD refs/heads/stable-trunk
expect_fail "live default changed" "not a topic" --branch stable-trunk --base release
[[ ! -e "$HOME/worktrees/demo/stable-trunk" ]] || fail "live default checked out"
git --git-dir="$remotes/acme/demo.git" symbolic-ref HEAD refs/heads/main

full_repo="$repo"
repo="$tmp_dir/single"
git clone -q --single-branch "file://$remotes/acme/demo.git" "$repo"
git -C "$repo" branch "$topic" "$c1"
expect_fail "narrow clone behind" "0 ahead and 1 behind" --branch "$topic"
git -C "$full_repo" push --quiet origin "release:refs/heads/fix-remote-only"
run --branch fix-remote-only || fail "narrow clone resume: $(cat "$tmp_dir/err")"
[[ "$(git -C "$HOME/worktrees/demo/fix-remote-only" rev-parse HEAD)" == "$c1" ]] || fail "narrow clone lost remote tip"
repo="$full_repo"

touch_issue 6
expect_fail "no new legacy branches" "requires --branch" 6
if git -C "$repo" show-ref --quiet --verify refs/heads/issue-6; then fail "created legacy branch"; fi

touch_issue 7 acme_demo 'fix: Archive Cleanup'
run 7 --branch fix-archive-cleanup-7 || fail "create: $(cat "$tmp_dir/err")"
wt="$HOME/worktrees/demo/fix-archive-cleanup-7"
[[ "$(git -C "$wt" rev-parse HEAD)" == "$c2" ]] || fail "create: HEAD mismatch"
[[ "$(git -C "$wt" branch --show-current)" == fix-archive-cleanup-7 ]] || fail "create: branch mismatch"
expect_kv "create" "repo=acme/demo"
expect_kv "create" "remote=origin"
expect_kv "create" "base=main"
expect_kv "create" "merge_base=$c2"
expect_kv "create" "branch=fix-archive-cleanup-7"
expect_kv "create" "worktree=$wt"
expect_kv "create" "issue_title=fix: Archive Cleanup"
grep -qxF -- "issue_body:" "$tmp_dir/out" || fail "create: missing issue_body header"
grep -qxF -- "  Implement issue #7" "$tmp_dir/out" || fail "create: missing indented issue body content"
view_calls="$(grep -c '^issue view 7 ' "$FAKE_GH/calls" 2>/dev/null || true)"
[[ "$view_calls" == 1 ]] || fail "create: expected 1 gh issue view call, got $view_calls"

before_trees="$(git -C "$repo" worktree list --porcelain)"
run 7 --branch fix-archive-cleanup-7 || fail "rerun from repo: $(cat "$tmp_dir/err")"
(cd "$wt" && bash "$script" 7 --branch fix-archive-cleanup-7) >"$tmp_dir/out" 2>"$tmp_dir/err" ||
  fail "rerun inside worktree: $(cat "$tmp_dir/err")"
expect_kv "rerun inside worktree" "worktree=$wt"
[[ "$before_trees" == "$(git -C "$repo" worktree list --porcelain)" ]] ||
  fail "rerun: worktrees mutated"

touch_issue 7 acme_demo 'fix: Rename archive cleanup'
run 7 --branch fix-archive-cleanup-7 || fail "retitled: $(cat "$tmp_dir/err")"
expect_kv retitled "worktree=$wt"

touch_issue 9 acme_demo '修复归档/ZIP 文件名：../重复后缀'
run 9 --branch fix-archive-suffix-9 || fail "unicode title: $(cat "$tmp_dir/err")"
wt9="$HOME/worktrees/demo/fix-archive-suffix-9"
expect_kv unicode "worktree=$wt9"
expect_kv unicode "branch=fix-archive-suffix-9"
[[ "$(basename "$wt9")" == "$(git -C "$wt9" branch --show-current)" ]] || fail "issue: directory and branch differ"
expect_kv unicode "issue_title=修复归档/ZIP 文件名：../重复后缀"
run 9 --branch fix-archive-suffix-9 --dir "$wt9" || fail "unicode assigned: $(cat "$tmp_dir/err")"
expect_kv assigned "worktree=$wt9"
(cd "$wt9" && bash "$script" 9 --branch fix-archive-suffix-9 --dir .) >"$tmp_dir/out" 2>"$tmp_dir/err" ||
  fail "assigned current directory: $(cat "$tmp_dir/err")"
expect_kv "assigned current directory" "worktree=$wt9"

touch_issue 11 acme_demo 'Resume previous fix'
legacy="$HOME/worktrees/demo/issue-11"
git -C "$repo" worktree add -q -b issue-11 "$legacy" HEAD
run 11 || fail "legacy checkout: $(cat "$tmp_dir/err")"
expect_kv legacy "worktree=$legacy"

git -C "$repo" worktree add -q -b sandbox "$HOME/worktrees/demo/sandbox" HEAD
expect_fail "slash in new name" "invalid branch" --branch sandbox/hotfix
expect_fail "slash in new Issue name" "invalid branch" 42 --branch feat/release-42
expect_fail "slash in new assigned branch" "not a worktree" --branch fix/hotfix --dir "$tmp_dir/proposed"
[[ ! -e "$tmp_dir/proposed" ]] || fail "created non-flat assigned branch"
[[ -z "$(git -C "$HOME/worktrees/demo/sandbox" status --porcelain)" ]] || fail "nested default changed parent"

old_topic="$HOME/worktrees/demo/fix/current-task"
git -C "$repo" worktree add -q -b fix/current-task "$old_topic" HEAD
run --branch fix/current-task --dir "$old_topic" || fail "assigned existing branch: $(cat "$tmp_dir/err")"
expect_kv "assigned existing branch" "worktree=$old_topic"
literal_home='~'
home_relative="$literal_home/worktrees/demo/fix/current-task"
run --branch fix/current-task --dir "$home_relative" || fail "home-relative checkout: $(cat "$tmp_dir/err")"
expect_kv "home-relative checkout" "worktree=$old_topic"

proposed="$literal_home/worktrees/demo/fix/proposed"
mkdir -p "$repo/$proposed"
expect_fail "literal tilde is not the target" "not a worktree" --branch fix/proposed --dir "$proposed"
[[ ! -e "$HOME/worktrees/demo/fix/proposed" ]] || fail "created home-relative slash checkout"
if git -C "$repo" show-ref --quiet --verify refs/heads/fix/proposed; then fail "created slash branch"; fi

touch_issue 42 acme_demo 'Release'
run 42 --branch feat-release-42 || fail "release: $(cat "$tmp_dir/err")"
release_wt="$HOME/worktrees/demo/feat-release-42"
expect_fail "nested topic directory" "inside a Git checkout" --branch fix-hotfix --dir "$release_wt/hotfix"
expect_fail "nested assigned" "inside a Git checkout" --branch fix-nested --dir "$release_wt/subdir/nested"
expect_fail "indirect nesting" "inside a Git checkout" --branch fix-other --dir "$HOME/worktrees/demo/missing/../feat-release-42/other"
[[ ! -e "$release_wt/subdir" && -z "$(git -C "$release_wt" status --porcelain)" ]] || fail "nested topic changed parent"
run --branch fix-hotfix || fail "separate topic: $(cat "$tmp_dir/err")"

mv "$release_wt" "$tmp_dir/moved"
git clone -q "$remotes/acme/demo.git" "$release_wt"
expect_fail "replaced checkout" "expected 'feat-release-42'" 42 --branch feat-release-42
expect_fail "replaced assigned checkout" "expected 'feat-release-42'" 42 --branch feat-release-42 --dir "$release_wt"
[[ "$(git -C "$release_wt" branch --show-current)" == main ]] || fail "replacement branch moved"
git -C "$release_wt" switch -qc feat-release-42
expect_fail "same branch in another clone" "expected 'feat-release-42'" 42 --branch feat-release-42

touch_issue 8 acme_demo "custom dir"
custom="$tmp_dir/elsewhere/custom-8"
run 8 --branch feat-custom-dir-8 --dir "$custom" --base release || fail "custom dir/base: $(cat "$tmp_dir/err")"
[[ "$(git -C "$custom" rev-parse HEAD)" == "$c1" ]] || fail "custom base: HEAD mismatch"
[[ "$(git -C "$custom" branch --show-current)" == feat-custom-dir-8 ]] || fail "custom dir: branch mismatch"
expect_kv "custom dir/base" "base=release"
expect_kv "custom dir/base" "merge_base=$c1"
expect_kv "custom dir/base" "worktree=$custom"
[[ ! -e "$HOME/worktrees/demo/feat-custom-dir-8" ]] || fail "custom dir: default path created"

expect_fail "already checked out elsewhere" "already checked out at $custom" 8 --branch feat-custom-dir-8

other="$tmp_dir/other-clone"
git clone --quiet "$remotes/acme/demo.git" "$other" 2>/dev/null
git -C "$other" switch --quiet -c issue-10
git -C "$other" commit --quiet --allow-empty -m wip
wip="$(git -C "$other" rev-parse HEAD)"
git -C "$other" push --quiet origin issue-10
touch_issue 10 acme_demo "resume remote"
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
touch_issue 20 acme_demo "fork upstream"
run 20 --branch fix-fork-upstream-20 --repo acme/demo || fail "fork upstream issue: $(cat "$tmp_dir/err")"
expect_kv "fork upstream issue" "remote=upstream"
expect_kv "fork upstream issue" "merge_base=$c3"
[[ "$(git -C "$HOME/worktrees/demo/fix-fork-upstream-20" rev-parse HEAD)" == "$c3" ]] ||
  fail "fork upstream issue: shadowed or stale base used"

touch_issue 21 me_demo
run 21 --branch fix-fork-own-21 --repo me/demo || fail "fork own issue: $(cat "$tmp_dir/err")"
expect_kv "fork own issue" "remote=origin"
expect_kv "fork own issue" "merge_base=$fork_main"

touch_issue 22 other_thing
expect_fail "no matching remote" "no remote of this checkout points to other/thing" 22 --repo other/thing
touch_issue 23
expect_fail "missing base branch" "cannot fetch" 23 --branch fix-example-23 --repo acme/demo --base nonexistent
expect_fail "control char dir" "control character" 23 --branch fix-example-23 --repo acme/demo --dir "$tmp_dir/bad"$'\t'"dir"
expect_fail "non-numeric issue" "issue number is required" not-a-number

mkdir -p "$tmp_dir/plain-dir"
expect_fail "existing non-worktree dir" "not a worktree" 23 --branch fix-example-23 --repo acme/demo --dir "$tmp_dir/plain-dir"
expect_fail "wrong branch in existing worktree" "expected 'fix-example-23'" 23 --branch fix-example-23 --repo acme/demo --dir "$HOME/worktrees/demo/fix-fork-upstream-20"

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

touch_issue 26 acme_demo "feat: closed issue" "CLOSED"
expect_fail "closed issue rejected" "has state CLOSED" 26 --repo acme/demo
if git -C "$repo" show-ref --quiet --verify refs/heads/issue-26; then fail "closed issue: worktree created"; fi

touch_issue 27 acme_demo "feat: plain issue" "OPEN" "Fix startup" '[]'
run 27 --branch feat-example-27 --repo acme/demo || fail "plain issue: $(cat "$tmp_dir/err")"
expect_kv 'plain issue' 'branch=feat-example-27'

touch_issue 28 acme_demo "feat: old draft" "OPEN" "body" '[{"body":"[READY-FOR-CONFIRM]"}]'
run 28 --branch feat-example-28 --repo acme/demo || fail "legacy draft: $(cat "$tmp_dir/err")"
expect_kv 'legacy draft' 'branch=feat-example-28'

touch_issue 29 acme_demo "feat: stopped" "OPEN" "body" '[
  {"createdAt":"2026-01-01T00:00:00Z","body":"[STOP-THE-LINE]\nBlocked on API"},
  {"createdAt":"2026-01-02T00:00:00Z","body":"[READY-FOR-CONFIRM]"},
  {"createdAt":"2026-01-03T00:00:00Z","body":"> [RESOLVED]"},
  {"createdAt":"2026-01-04T00:00:00Z","isMinimized":true,"body":"[RESOLVED]"}
]'
expect_fail "unresolved blocker" "open \[STOP-THE-LINE\]" 29 --repo acme/demo
if git -C "$repo" show-ref --quiet --verify refs/heads/issue-29; then fail 'blocked issue created worktree'; fi

touch_issue 30 acme_demo "feat: resolved" "OPEN" "body" '[
  {"createdAt":"2026-01-03T00:00:00Z","body":"\r\n[RESOLVED] Fixed API"},
  {"createdAt":"2026-01-01T00:00:00Z","body":"[STOP-THE-LINE]"}
]'
run 30 --branch feat-example-30 --repo acme/demo || fail "resolved: $(cat "$tmp_dir/err")"
expect_kv 'resolved' 'branch=feat-example-30'

touch_issue 31 other_thing "feat: gate before remote" "OPEN" "body" '[{"body":"[STOP-THE-LINE]"}]'
expect_fail "gate fails before remote match/fetch" "open \[STOP-THE-LINE\]" 31 --repo other/thing

touch_issue 32 acme_demo "feat: confirmed with chatter and minimized stop" "OPEN" "Contract body 32" '[
  {"createdAt":"2026-01-01T00:00:00Z","isMinimized":false,"body":"[STOP-THE-LINE]\nOld blocker"},
  {"createdAt":"2026-01-02T00:00:00Z","isMinimized":false,"body":"[CONFIRMED]\nResolved"},
  {"createdAt":"2026-01-03T00:00:00Z","isMinimized":true,"body":"[STOP-THE-LINE]\nMinimized"},
  {"createdAt":"2026-01-04T00:00:00Z","isMinimized":false,"body":"Just a regular comment"}
]'
run 32 --branch feat-example-32 --repo acme/demo || fail "confirmed after stop + chatter + minimized stop should pass: $(cat "$tmp_dir/err")"
expect_kv "confirmed complex" "issue_title=feat: confirmed with chatter and minimized stop"
grep -qxF -- "  Contract body 32" "$tmp_dir/out" || fail "confirmed complex: missing indented body"
view_calls_32="$(grep -c '^issue view 32 ' "$FAKE_GH/calls" 2>/dev/null || true)"
[[ "$view_calls_32" == 1 ]] || fail "confirmed complex: expected 1 gh issue view call, got $view_calls_32"


jq -n '{number:33, title:"feat: missing state", body:"body", comments:[{"createdAt":"2026-01-01T00:00:00Z","isMinimized":false,"body":"[CONFIRMED]"}]}' >"$FAKE_GH/acme_demo-33.json"
expect_fail "missing state rejected" "has state missing" 33 --repo acme/demo
if git -C "$repo" show-ref --quiet --verify refs/heads/issue-33; then fail "missing state: worktree created"; fi

touch_issue 34 acme_demo "feat: injected metadata" "OPEN" 'worktree=/wrong\nbranch=evil'
run 34 --branch feat-example-34 --repo acme/demo || fail "injected metadata issue should pass: $(cat "$tmp_dir/err")"
! grep -qxF -- "worktree=/wrong" "$tmp_dir/out" || fail "injected metadata: unindented worktree line"
! grep -qxF -- "branch=evil" "$tmp_dir/out" || fail "injected metadata: unindented branch line"
grep -qxF -- "  worktree=/wrong" "$tmp_dir/out" || fail "injected metadata: expected indented worktree line"


pr_ok="$tmp_dir/pr-ok.md"
cat >"$pr_ok" <<'EOF'
## Summary

```mermaid
flowchart LR
  A["cli.py"] --> B["executor.py (pure)"]
```

### 1. Decouple retry config
- **Idea**: Parse retry flags in `cli.py` and pass `RetryPolicy` instead of reading env inside `executor.py`.
- **Verification**: With `JOB_MAX_RETRIES=99`, passing `--retries 2` retried twice instead of 99 times.

## Gates

- Head SHA: `0123456789abcdef0123456789abcdef01234567`
- Repo checks: `PASS`

## Risks / Not Proven

- Staging Redis cluster not exercised.
EOF
bash "$script" --check "$pr_ok" >/dev/null || fail "valid PR body should pass --check"

pr_bad="$tmp_dir/pr-bad.md"
cat >"$pr_bad" <<'EOF'
## Summary
- **Verification**: 这是一段刻意拉长超过七十五个字符上限的验证流水账，把所有命令过程和细节全塞在一行里验证硬拦截，同时塞入 42 passed in 3.4s 和 <strong>HTML</strong> 以及 <One short sentence> 占位符。
## Gates
- Head SHA: `short`
EOF
rc=0
bash "$script" --check "$pr_bad" >"$tmp_dir/pr-bad.out" 2>"$tmp_dir/pr-bad.err" || rc=$?
[[ $rc -eq 1 ]] || fail "invalid PR body must exit 1, got $rc"
for pat in "verification bullet too long" "raw test pass count" "raw HTML" "unfilled template placeholder" "missing required section: ## Risks / Not Proven" "40-char Head SHA" "Repo checks"; do
  grep -qF -- "$pat" "$tmp_dir/pr-bad.err" || fail "start-task --check missing /$pat/: $(cat "$tmp_dir/pr-bad.err")"
done
expect_fail "--check combined with --template" "--template cannot be combined" --template --check "$pr_ok"


pr_code_ok="$tmp_dir/pr-code-ok.md"
cat >"$pr_code_ok" <<'EOF'
## Summary
- **Idea**: 为 `results.css` 补上匹配词 `<span>` 的前景色规则，不影响 `start-task.sh <issue>`。
- **Verification**: 输入搜索词后匹配文本 `<span>` 显示为红色。
## Gates
- Head SHA: `0123456789abcdef0123456789abcdef01234567`
- Repo checks: `PASS`
## Risks / Not Proven
- None.
EOF
bash "$script" --check "$pr_code_ok" >/dev/null || fail "valid PR with inline HTML code and <issue> prose must pass"

pr_edge="$tmp_dir/pr-edge.md"
cat >"$pr_edge" <<'EOF'
Closes #<issue>
## Summary
```mermaid
graphical
  A[cli.py] --> B[executor.py]
```
```mermaid
flowchart LR
  A[one] --> B[two]
```
- **Verification**: 环境变量中设定了九十九次重试时，以命令行显式指定的两次为准，并且直接通过执行器传
  入重试策略时仍然只会重试两次，旧版本会忽略调用方传入的策略并静默地重试九十九次。
- **Idea**: 运行 pytest：42 passed，测试日志共计14320字节，<p>布局标签</p>。
## Gates
- Head SHA: `0123456789abcdef0123456789abcdef012345678`
- Repo checks: `PASS`
## Risks / Not Proven
- None.
EOF
rc=0
bash "$script" --check "$pr_edge" >"$tmp_dir/pr-edge.out" 2>"$tmp_dir/pr-edge.err" || rc=$?
[[ $rc -eq 1 ]] || fail "edge-case PR body must exit 1, got $rc"
for pat in "unfilled template placeholder" "verification bullet too long" "raw test pass count" "raw byte count" "raw HTML layout tag" "at most one mermaid diagram" "unsupported mermaid diagram type" "quote mermaid node labels" "40-char Head SHA"; do
  grep -qF -- "$pat" "$tmp_dir/pr-edge.err" || fail "start-task --check edge missing /$pat/: $(cat "$tmp_dir/pr-edge.err")"
done
expect_fail "--check empty with --template" "non-empty file path" --check "" --template
expect_fail "--check empty with issue number" "non-empty file path" --check "" 42
expect_fail "--check whitespace path" "non-empty file path" --check "   " 42


pr_real_ok="$tmp_dir/pr-real-ok.md"
cat >"$pr_real_ok" <<'EOF'
## Summary
```mermaid
flowchart LR
  A["app/users/[id]/page.tsx"] --> B["读取 jobs[0]"] --> C{"是否命中"} --> D("返回")
```
- **Idea**: 代理透传上游状态码，不做改写。
- **Verification**: HTTP 404 passed through the proxy unchanged.
## Gates
- Head SHA: `0123456789abcdef0123456789abcdef01234567`
- Repo checks: `PASS`
## Risks / Not Proven
- None.
EOF
bash "$script" --check "$pr_real_ok" >/dev/null || fail "quoted bracket/route mermaid and HTTP 404 passed through must pass PR check"

for bad_body in \
  $'## Summary\n```mermaid\nflowchart LR\n  A{是否重试} --> B["结束"]\n```\n- **Idea**: 短说明。\n## Gates\n- Head SHA: `0123456789abcdef0123456789abcdef01234567`\n- Repo checks: `PASS`\n## Risks / Not Proven\n- None.\n' \
  $'## Summary\n```mermaid\nflowchart LR\n  A(开始) --> B["结束"]\n```\n- **Idea**: 短说明。\n## Gates\n- Head SHA: `0123456789abcdef0123456789abcdef01234567`\n- Repo checks: `PASS`\n## Risks / Not Proven\n- None.\n' \
  $'## Summary\n- **Verification**: 42 个单元测试通过。\n## Gates\n- Head SHA: `0123456789abcdef0123456789abcdef01234567`\n- Repo checks: `PASS`\n## Risks / Not Proven\n- None.\n' \
  $'## Summary\n- **Verification**: 42 个测试用例全部通过。\n## Gates\n- Head SHA: `0123456789abcdef0123456789abcdef01234567`\n- Repo checks: `PASS`\n## Risks / Not Proven\n- None.\n' \
  $'## Summary\n- **环境变量中设定了九十九次重试时，以命令行显式指定的两次为准，并且直接通过执行器传\n  入重试策略时仍然只会重试两次，旧版本会忽略调用方传入的策略并静默地重试九十九次导致超时。**\n## Gates\n- Head SHA: `0123456789abcdef0123456789abcdef01234567`\n- Repo checks: `PASS`\n## Risks / Not Proven\n- None.\n'; do
  printf '%s' "$bad_body" >"$tmp_dir/pr-case.md"
  if bash "$script" --check "$tmp_dir/pr-case.md" >/dev/null 2>"$tmp_dir/pr-case.err"; then
    fail "expected start-task --check failure for case"
  fi
done


for noise_line in 'pytest：42 passed。' "pytest：\`42 passed\`。" 'pytest: 42 passed locally.'; do
  cat >"$tmp_dir/pr-noise.md" <<EOF
## Summary
- **Verification**: $noise_line
## Gates
- Head SHA: \`0123456789abcdef0123456789abcdef01234567\`
- Repo checks: \`PASS\`
## Risks / Not Proven
- None.
EOF
  rc=0
  bash "$script" --check "$tmp_dir/pr-noise.md" >/dev/null 2>"$tmp_dir/pr-noise.err" || rc=$?
  [[ $rc -eq 1 ]] || fail "start-task --check must reject test count ($noise_line), got $rc"
  grep -qF -- "raw test pass count" "$tmp_dir/pr-noise.err" || fail "start-task --check wrong error for ($noise_line): $(cat "$tmp_dir/pr-noise.err")"
done

echo "[OK] start-task.sh"
