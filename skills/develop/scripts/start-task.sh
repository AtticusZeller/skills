#!/usr/bin/env bash
# Create (or reuse) the branch and worktree for a GitHub issue and record them in the issue body.
set -Eeuo pipefail

usage() {
  cat <<'EOF'
Usage: start-task.sh <issue> [options]

Run inside a checkout of the repository (main checkout or any of its worktrees).
Reads the issue's workspace block, creates the branch and worktree it describes
(or reuses them), and writes the resolved values back into the issue. Safe to rerun.

Options:
  --repo <owner/name>  GitHub repository (default: the one gh resolves for this checkout)
  --base <branch>      Base branch (default: issue block, then origin's default branch)
  --start <commit>     Start commit (default: issue block, then origin/<base>)
  --branch <name>      Work branch (default: issue block, then issue-<issue>)
  --dir <path>         Worktree path (default: issue block, then ~/worktrees/<repo>/<branch>)
  -h, --help           Show this help

Workspace block in the issue body (keys may be empty or missing):
  <!-- workspace -->
  - base: `main`
  - start: `<sha>`
  - branch: `<name>`
  - worktree: `<path>`
  <!-- /workspace -->
EOF
}

die() {
  printf '[ERROR] %s\n' "$*" >&2
  exit 1
}

info() {
  printf '[INFO] %s\n' "$*"
}

issue=""
repo=""
opt_base=""
opt_start=""
opt_branch=""
opt_dir=""

while (($#)); do
  case "$1" in
    --repo | --base | --start | --branch | --dir)
      (($# >= 2)) || die "$1 requires a value"
      case "$1" in
        --repo) repo="$2" ;;
        --base) opt_base="$2" ;;
        --start) opt_start="$2" ;;
        --branch) opt_branch="$2" ;;
        --dir) opt_dir="$2" ;;
      esac
      shift 2
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    -*)
      usage >&2
      die "unknown option: $1"
      ;;
    *)
      [[ -z "$issue" ]] || die "unexpected argument: $1"
      issue="$1"
      shift
      ;;
  esac
done

[[ "$issue" =~ ^[0-9]+$ ]] || {
  usage >&2
  die "an issue number is required"
}

git rev-parse --git-dir >/dev/null 2>&1 || die "not inside a git repository"

if [[ -z "$repo" ]]; then
  repo="$(gh repo view --json nameWithOwner --jq .nameWithOwner)" ||
    die "cannot resolve the GitHub repository; pass --repo"
fi
repo_name="${repo##*/}"

tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT

gh issue view "$issue" -R "$repo" --json body --jq .body >"$tmp_dir/raw" ||
  die "cannot read issue #$issue in $repo"
tr -d '\r' <"$tmp_dir/raw" >"$tmp_dir/old"
opening="$(grep -cE '^<!-- workspace -->[[:space:]]*$' "$tmp_dir/old" || true)"
closing="$(grep -cE '^<!-- /workspace -->[[:space:]]*$' "$tmp_dir/old" || true)"
[[ "$opening" == "$closing" && "$opening" -le 1 ]] ||
  die "issue #$issue needs at most one <!-- workspace --> ... <!-- /workspace --> pair (found $opening opening, $closing closing)"

block_value() {
  awk -v key="$1" '
    /^<!-- workspace -->[[:space:]]*$/ { inside = 1; next }
    /^<!-- \/workspace -->[[:space:]]*$/ { inside = 0; next }
    inside {
      prefix = "- " key ":"
      if (index($0, prefix) == 1) {
        value = substr($0, length(prefix) + 1)
        gsub(/`/, "", value)
        gsub(/^[[:space:]]+|[[:space:]]+$/, "", value)
        print value
        exit
      }
    }
  ' "$tmp_dir/old"
}

git fetch --quiet origin || die "git fetch origin failed"

base="${opt_base:-$(block_value base)}"
if [[ -z "$base" ]]; then
  base="$(git symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null || true)"
  base="${base#origin/}"
fi
if [[ -z "$base" ]]; then
  base="$(gh repo view "$repo" --json defaultBranchRef --jq .defaultBranchRef.name)" ||
    die "cannot resolve the default branch; pass --base"
fi

start_ref="${opt_start:-$(block_value start)}"
start_ref="${start_ref:-origin/$base}"
start="$(git rev-parse --quiet --verify "${start_ref}^{commit}")" ||
  die "start commit '$start_ref' does not exist locally after fetch; fix the issue's workspace block or pass --start"

branch="${opt_branch:-$(block_value branch)}"
branch="${branch:-issue-$issue}"
git check-ref-format --branch "$branch" >/dev/null 2>&1 || die "invalid branch name: $branch"

worktree_display="${opt_dir:-$(block_value worktree)}"
worktree_display="${worktree_display:-~/worktrees/$repo_name/$branch}"
# The issue records paths under $HOME with a literal "~" so they read the same on every machine.
# shellcheck disable=SC2088
case "$worktree_display" in
  "~") worktree="$HOME" ;;
  "~/"*) worktree="$HOME/${worktree_display#\~/}" ;;
  /*) worktree="$worktree_display" ;;
  *) worktree="$PWD/$worktree_display" ;;
esac
# shellcheck disable=SC2088
case "$worktree" in
  "$HOME"/*) worktree_display="~/${worktree#"$HOME"/}" ;;
  *) worktree_display="$worktree" ;;
esac

# Branch checked out at each existing worktree path, one "path<TAB>branch" per line.
git worktree list --porcelain | awk '
  /^worktree / { path = substr($0, 10) }
  /^branch / { sub("refs/heads/", "", $2); print path "\t" $2 }
' >"$tmp_dir/worktrees"

canonical() {
  (cd "$1" 2>/dev/null && pwd -P)
}

if git show-ref --verify --quiet "refs/heads/$branch"; then
  branch_ref="refs/heads/$branch"
elif git show-ref --verify --quiet "refs/remotes/origin/$branch"; then
  branch_ref="refs/remotes/origin/$branch"
else
  branch_ref=""
fi
if [[ -n "$branch_ref" ]]; then
  git merge-base --is-ancestor "$start" "$branch_ref" ||
    die "branch '$branch' does not contain start commit $start; fix the issue's workspace block"
fi

existing_branch=""
if [[ -e "$worktree" ]]; then
  target_real="$(canonical "$worktree")" || die "$worktree exists and is not a directory"
  while IFS=$'\t' read -r path checked_out; do
    if [[ "$(canonical "$path" || true)" == "$target_real" ]]; then
      existing_branch="$checked_out"
      break
    fi
  done <"$tmp_dir/worktrees"
  [[ -n "$existing_branch" ]] || die "$worktree exists but is not a worktree of this repository"
  [[ "$existing_branch" == "$branch" ]] ||
    die "$worktree has branch '$existing_branch' checked out, expected '$branch'"
  info "worktree already exists: $worktree"
else
  while IFS=$'\t' read -r path checked_out; do
    [[ "$checked_out" != "$branch" ]] ||
      die "branch '$branch' is already checked out at $path; pass --dir $path or record that path in the issue"
  done <"$tmp_dir/worktrees"

  mkdir -p "$(dirname "$worktree")"
  if [[ "$branch_ref" == refs/heads/* ]]; then
    git worktree add --quiet "$worktree" "$branch"
    info "checked out existing branch $branch at $worktree"
  elif [[ -n "$branch_ref" ]]; then
    git worktree add --quiet --track -b "$branch" "$worktree" "origin/$branch"
    info "checked out origin/$branch at $worktree"
  else
    git worktree add --quiet --no-track -b "$branch" "$worktree" "$start"
    info "created branch $branch from $start at $worktree"
  fi
fi

cat >"$tmp_dir/block" <<EOF
<!-- workspace -->
- base: \`$base\`
- start: \`$start\`
- branch: \`$branch\`
- worktree: \`$worktree_display\`
<!-- /workspace -->
EOF

if [[ "$opening" == 1 ]]; then
  awk -v block_file="$tmp_dir/block" '
    /^<!-- workspace -->[[:space:]]*$/ {
      while ((getline line < block_file) > 0) print line
      skipping = 1
      next
    }
    skipping && /^<!-- \/workspace -->[[:space:]]*$/ { skipping = 0; next }
    !skipping { print }
  ' "$tmp_dir/old" >"$tmp_dir/new"
else
  {
    cat "$tmp_dir/old"
    [[ ! -s "$tmp_dir/old" ]] || printf '\n\n'
    printf '## Workspace\n\n'
    cat "$tmp_dir/block"
  } >"$tmp_dir/new"
fi

# Compare without trailing newlines: gh strips them when it prints the body.
if [[ "$(cat "$tmp_dir/old")" == "$(cat "$tmp_dir/new")" ]]; then
  info "issue #$issue already records this workspace"
else
  gh issue edit "$issue" -R "$repo" --body-file "$tmp_dir/new" >/dev/null
  info "recorded the workspace in issue #$issue"
fi

printf 'branch=%s\nstart=%s\nworktree=%s\n' "$branch" "$start" "$worktree"
