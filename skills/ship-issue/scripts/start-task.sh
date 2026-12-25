#!/usr/bin/env bash
set -Eeuo pipefail

usage() {
  cat <<'EOF'
Usage: start-task.sh <issue> [--repo owner/repo] [--base branch] [--dir path]
       start-task.sh --template

Run inside a checkout of the repository the issue belongs to (main checkout or any of
its worktrees). Verifies the issue is OPEN, non-[RFC], and latest status [CONFIRMED]
before fetching or mutating git state. Matches the remote for <owner/repo>, fetches it,
refuses to overwrite a behind or diverged local branch, creates or reuses fixed branch
issue-<N> and worktree ~/worktrees/<repo>/issue-<N> (or --dir), prints resolved metadata
(repo, remote, base, merge_base, branch, worktree, issue_title) and the issue body, and
never modifies the GitHub issue body. Safe to rerun.

Options:
  --repo <owner/name>  Repository of the issue and code (default: resolved by gh here)
  --base <branch>      Base branch on the matched remote (default: remote HEAD / default branch)
  --dir <path>         Worktree path (default: ~/worktrees/<repo>/issue-<N>)
  --template           Print the pull request body template verbatim and exit
  -h, --help           Show this help
EOF
}

die() {
  printf '[ERROR] %s\n' "$*" >&2
  exit 1
}

info() {
  printf '[INFO] %s\n' "$*" >&2
}

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
template_file="$script_dir/../assets/pr.template.md"

issue=""
repo=""
opt_base=""
opt_dir=""
opt_template=false

while (($#)); do
  case "$1" in
    --repo | --base | --dir)
      (($# >= 2)) || die "$1 requires a value"
      case "$1" in
        --repo) repo="$2" ;;
        --base) opt_base="$2" ;;
        --dir) opt_dir="$2" ;;
      esac
      shift 2
      ;;
    --template)
      opt_template=true
      shift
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

if [[ "$opt_template" == true ]]; then
  [[ -z "$issue" && -z "$repo" && -z "$opt_base" && -z "$opt_dir" ]] ||
    die "--template cannot be combined with other arguments"
  [[ -f "$template_file" ]] || die "missing template: $template_file"
  cat "$template_file"
  exit 0
fi

[[ "$issue" =~ ^[0-9]+$ ]] || {
  usage >&2
  die "an issue number is required"
}

git rev-parse --git-dir >/dev/null 2>&1 || die "not inside a git repository"
command -v gh >/dev/null 2>&1 || die "gh CLI is required"
command -v jq >/dev/null 2>&1 || die "jq is required"

if [[ -z "$repo" ]]; then
  repo="$(gh repo view --json nameWithOwner --jq .nameWithOwner)" ||
    die "cannot resolve the GitHub repository; pass --repo"
fi
repo_name="${repo##*/}"

issue_json="$(gh issue view "$issue" -R "$repo" --json number,title,state,body,comments)" ||
  die "cannot read issue #$issue in $repo"

issue_payload="$(jq -er --arg issue "$issue" --arg repo "$repo" '
  (.title // "" | gsub("[\r\n]+"; " ")) as $title
  | (.state // "") as $state
  | if ($title | gsub("^\\s+"; "") | test("^\\[RFC(?:\\s*/\\s*[^\\]]+)?\\](?:\\s|$)"; "i")) then
      error("issue #\($issue) in \($repo) has an [RFC] title (\($title)); split it into a single-owner implementation issue via /plan-issue before starting a task")
    elif $state != "OPEN" then
      error("issue #\($issue) in \($repo) has state \(if $state == "" then "missing" else $state end); only OPEN issues can be started")
    else
      ((.comments // [])
        | map(select((.isMinimized // false) | not))
        | sort_by(.createdAt // "")
        | map((.body // "") | gsub("\r"; "") | split("\n") | map(gsub("^\\s+|\\s+$"; "")) | map(select(length > 0)) | (.[0] // "")
              | capture("^\\[(?<m>CONFIRMED|STOP-THE-LINE|READY-FOR-CONFIRM)\\](?:\\s|$)")?.m // empty)
        | (.[-1] // "")) as $m
      | if $m == "STOP-THE-LINE" then
          error("issue #\($issue) in \($repo) has an open [STOP-THE-LINE]; resolve it via /plan-issue before starting a task")
        elif $m == "READY-FOR-CONFIRM" then
          error("issue #\($issue) in \($repo) is awaiting confirmation ([READY-FOR-CONFIRM]); wait for [CONFIRMED] before starting a task")
        elif $m != "CONFIRMED" then
          error("issue #\($issue) in \($repo) is not [CONFIRMED]; confirm the issue contract before starting a task")
        else
          "issue_title=\($title)" +
          ((.body // "" | gsub("\r"; "")) as $b |
            if $b == "" then ""
            else "\nissue_body:\n" + ($b | split("\n") | map("  " + .) | join("\n"))
            end)
        end
    end
' <<<"$issue_json")" || exit 1

repo_of_url() {
  local url="${1%/}"
  url="${url%.git}"
  url="${url//:/\/}"
  printf '%s/%s\n' "$(basename "$(dirname "$url")")" "$(basename "$url")"
}

same_repo() {
  [[ "$(tr '[:upper:]' '[:lower:]' <<<"$1")" == "$(tr '[:upper:]' '[:lower:]' <<<"$2")" ]]
}

remote=""
for candidate in $(git remote); do
  if same_repo "$(repo_of_url "$(git remote get-url "$candidate")")" "$repo"; then
    remote="$candidate"
    break
  fi
done
if [[ -z "$remote" ]]; then
  remotes_list="$(git remote -v | awk '$3 == "(fetch)" { print "  " $1 "  " $2 }')"
  die "no remote of this checkout points to $repo; run from a checkout of $repo or add it as a remote. Remotes here:
$remotes_list"
fi

git fetch --quiet "$remote" || die "git fetch $remote failed"
tracking="refs/remotes/$remote"

base="$opt_base"
if [[ -z "$base" ]]; then
  base="$(git symbolic-ref --quiet "$tracking/HEAD" 2>/dev/null || true)"
  base="${base#"$tracking"/}"
fi
if [[ -z "$base" ]]; then
  base="$(gh repo view "$repo" --json defaultBranchRef --jq .defaultBranchRef.name)" ||
    die "cannot resolve the default branch of $repo; pass --base"
fi

base_commit="$(git rev-parse --quiet --verify "$tracking/$base^{commit}")" ||
  die "base branch '$remote/$base' does not exist locally after fetch; check --base"

branch="issue-$issue"
git check-ref-format --branch "$branch" >/dev/null 2>&1 || die "invalid branch name: $branch"

tilde='~'
worktree_input="${opt_dir:-$tilde/worktrees/$repo_name/$branch}"
if [[ "$worktree_input" =~ [[:cntrl:]] ]]; then
  die "worktree path contains a control character"
fi
case "$worktree_input" in
  "$tilde") worktree="$HOME" ;;
  "$tilde"/*) worktree="$HOME/${worktree_input#"$tilde"/}" ;;
  /*) worktree="$worktree_input" ;;
  *) worktree="$PWD/$worktree_input" ;;
esac

remote_branch=""
if git show-ref --verify --quiet "$tracking/$branch"; then
  remote_branch="$tracking/$branch"
fi
if git show-ref --verify --quiet "refs/heads/$branch"; then
  branch_ref="refs/heads/$branch"
else
  branch_ref="$remote_branch"
fi

if [[ "$branch_ref" == refs/heads/* && -n "$remote_branch" ]] &&
  ! git merge-base --is-ancestor "$remote_branch" "$branch_ref"; then
  read -r ahead behind < <(git rev-list --left-right --count "$branch_ref...$remote_branch")
  die "local branch '$branch' is $ahead ahead and $behind behind ${remote_branch#refs/remotes/}; integrate the remote commits yourself, then rerun"
fi

tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT

git worktree list --porcelain | awk '
  /^worktree / { path = substr($0, 10); branch = "" }
  /^branch / { sub("refs/heads/", "", $2); branch = $2 }
  /^$/ { if (path != "") print path "\t" branch; path = ""; branch = "" }
  END { if (path != "") print path "\t" branch }
' >"$tmp_dir/worktrees"

canonical() {
  (cd "$1" 2>/dev/null && pwd -P)
}

if [[ -e "$worktree" ]]; then
  target_real="$(canonical "$worktree")" || die "$worktree exists and is not a directory"
  matched=false
  existing_branch=""
  while IFS=$'\t' read -r path checked_out; do
    if [[ "$(canonical "$path" || true)" == "$target_real" ]]; then
      matched=true
      existing_branch="$checked_out"
      break
    fi
  done <"$tmp_dir/worktrees"
  [[ "$matched" == true ]] || die "$worktree exists but is not a worktree of this repository"
  [[ "$existing_branch" == "$branch" ]] ||
    die "$worktree has branch '${existing_branch:-detached HEAD}' checked out, expected '$branch'"
  info "reusing worktree: $worktree"
else
  while IFS=$'\t' read -r path checked_out; do
    [[ "$checked_out" != "$branch" ]] ||
      die "branch '$branch' is already checked out at $path; pass --dir $path"
  done <"$tmp_dir/worktrees"

  mkdir -p "$(dirname "$worktree")"
  if [[ "$branch_ref" == refs/heads/* ]]; then
    git worktree add --quiet "$worktree" "$branch"
    info "checked out existing branch $branch at $worktree"
  elif [[ -n "$branch_ref" ]]; then
    git worktree add --quiet --track -b "$branch" "$worktree" "$branch_ref"
    info "checked out ${branch_ref#refs/remotes/} at $worktree"
  else
    git worktree add --quiet --no-track -b "$branch" "$worktree" "$base_commit"
    info "created branch $branch from $remote/$base at $worktree"
  fi
fi

merge_base="$(git -C "$worktree" merge-base "$tracking/$base" HEAD)" ||
  die "branch '$branch' shares no common ancestor with $remote/$base"

printf 'repo=%s\nremote=%s\nbase=%s\nmerge_base=%s\nbranch=%s\nworktree=%s\n%s\n' \
  "$repo" "$remote" "$base" "$merge_base" "$branch" "$worktree" "$issue_payload"
