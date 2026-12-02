#!/usr/bin/env bash
set -Eeuo pipefail

usage() {
  cat <<'EOF'
Usage: patch-id.sh [--repo path] [--base ref] [--head ref] [--compare expected-id]
       patch-id.sh --template

Compute the stable git patch-id for the diff between merge-base(<base>, <head>) and <head>.
Prints the 40-character lowercase hex patch-id to stdout.

Options:
  --repo <path>          Git repository or worktree path (default: .)
  --base <ref>           Base ref (default: origin/HEAD, origin/main, main, or master)
  --head <ref>           Head ref (default: HEAD)
  --compare <patch-id>   Compare computed patch-id against a 40-char hex expected value
  --template             Print the verdict comment template verbatim and exit
  -h, --help             Show this help

Exit codes:
  0  Patch-id computed (and matches --compare when provided), or template/help printed
  1  Computed patch-id does not match --compare
  2  Invalid usage, bad ref, empty diff, or git error
EOF
}

die() {
  printf '[ERROR] %s\n' "$*" >&2
  exit 2
}

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
template_file="$script_dir/../assets/verdict.template.md"

repo_path="."
base_ref=""
head_ref="HEAD"
opt_compare=""
opt_template=false
has_other_opts=false

while (($#)); do
  case "$1" in
    --repo | --base | --head | --compare)
      (($# >= 2)) || die "$1 requires a value"
      has_other_opts=true
      case "$1" in
        --repo) repo_path="$2" ;;
        --base) base_ref="$2" ;;
        --head) head_ref="$2" ;;
        --compare) opt_compare="$2" ;;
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
    *)
      usage >&2
      die "unexpected argument: $1"
      ;;
  esac
done

if [[ "$opt_template" == true ]]; then
  [[ "$has_other_opts" == false ]] ||
    die "--template cannot be combined with other arguments"
  [[ -f "$template_file" ]] || die "missing template: $template_file"
  cat "$template_file"
  exit 0
fi

expected=""
if [[ -n "$opt_compare" ]]; then
  expected="$(tr '[:upper:]' '[:lower:]' <<<"$opt_compare")"
  [[ "$expected" =~ ^[0-9a-f]{40}$ ]] ||
    die "--compare requires a 40-character hex patch-id, got '$opt_compare'"
fi

[[ -d "$repo_path" ]] || die "repository path does not exist: $repo_path"
git -C "$repo_path" rev-parse --git-dir >/dev/null 2>&1 ||
  die "not a git repository: $repo_path"

if [[ -z "$base_ref" ]]; then
  if sym="$(git -C "$repo_path" symbolic-ref --quiet refs/remotes/origin/HEAD 2>/dev/null)"; then
    base_ref="$sym"
  else
    for candidate in refs/remotes/origin/main refs/heads/main refs/remotes/origin/master refs/heads/master; do
      if git -C "$repo_path" rev-parse --quiet --verify "${candidate}^{commit}" >/dev/null 2>&1; then
        base_ref="$candidate"
        break
      fi
    done
  fi
  [[ -n "$base_ref" ]] || die "cannot determine default base ref; pass --base"
fi

base_commit="$(git -C "$repo_path" rev-parse --quiet --verify "${base_ref}^{commit}")" ||
  die "cannot resolve base ref '$base_ref'"
head_commit="$(git -C "$repo_path" rev-parse --quiet --verify "${head_ref}^{commit}")" ||
  die "cannot resolve head ref '$head_ref'"

merge_base="$(git -C "$repo_path" merge-base "$base_commit" "$head_commit" 2>/dev/null)" ||
  die "no common ancestor between '$base_ref' and '$head_ref'"

tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT

git -C "$repo_path" diff --no-ext-diff --no-color "$merge_base" "$head_commit" >"$tmp_dir/diff" ||
  die "git diff failed between $merge_base and $head_commit"

[[ -s "$tmp_dir/diff" ]] ||
  die "empty diff between merge-base ${merge_base:0:12} and ${head_commit:0:12}"

patch_out="$(git patch-id --stable <"$tmp_dir/diff")" ||
  die "git patch-id failed"
read -r patch_id _ <<<"$patch_out"

[[ "$patch_id" =~ ^[0-9a-f]{40}$ ]] ||
  die "empty or invalid patch-id computed for diff between ${merge_base:0:12} and ${head_commit:0:12}"

printf '%s\n' "$patch_id"

if [[ -n "$expected" ]]; then
  if [[ "$patch_id" == "$expected" ]]; then
    exit 0
  fi
  printf '[MISMATCH] expected %s, got %s\n' "$expected" "$patch_id" >&2
  exit 1
fi
