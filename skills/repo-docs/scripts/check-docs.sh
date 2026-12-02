#!/usr/bin/env bash
# Fail when a documentation directory holds a file that its allowlist does not permit.
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: check-docs.sh [--allowlist FILE] [DOCS_DIR]
       check-docs.sh --staged [DOCS_DIR]

Checks every file under DOCS_DIR (default: docs) against the glob patterns in
the allowlist (default: DOCS_DIR/.docs-allowlist).

Default (scan) mode reads the working tree. Inside a git work tree it checks
files git would track (tracked, or untracked and not ignored); outside git it
checks every file. --allowlist reads an allowlist from elsewhere, which audits
a repository without writing to it.

--staged (index mode, for pre-commit hooks) resolves DOCS_DIR to a path in the
repository and reads both the file list and the allowlist from the git index,
so it checks exactly the snapshot being committed; the working-tree directory
is never read and need not exist.

Allowlist format: one pattern per line, relative to DOCS_DIR, optionally
followed by "# description". Lines starting with "#" are comments.
  *     matches within one path segment
  **/   matches zero or more directories
  ?     matches one character other than "/"

Exit status: 0 all files allowed, 1 disallowed files found, 2 usage or setup error.
EOF
}

die() {
  printf 'check-docs: %s\n' "$1" >&2
  exit 2
}

trim() {
  local s=$1
  s="${s#"${s%%[![:space:]]*}"}"
  s="${s%"${s##*[![:space:]]}"}"
  printf '%s' "$s"
}

repo_relative() {
  local segs=() kept=() seg IFS=/
  read -ra segs <<<"$1"
  for seg in ${segs[@]+"${segs[@]}"}; do
    case $seg in
      '' | .) ;;
      ..)
        ((${#kept[@]})) || return 1
        unset "kept[$((${#kept[@]} - 1))]"
        ;;
      *) kept+=("$seg") ;;
    esac
  done
  printf '%s' "${kept[*]+"${kept[*]}"}"
}

glob_to_ere() {
  local glob=$1 out='' i=0 c
  while ((i < ${#glob})); do
    c=${glob:i:1}
    case $c in
      '*')
        if [[ ${glob:i+1:1} == '*' ]]; then
          if [[ ${glob:i+2:1} == '/' ]]; then
            out+='(.*/)?'
            i=$((i + 3))
          else
            out+='.*'
            i=$((i + 2))
          fi
          continue
        fi
        out+='[^/]*'
        ;;
      '?') out+='[^/]' ;;
      '.' | '+' | '(' | ')' | '|' | '^' | '$' | '{' | '}' | '[' | ']' | \\) out+="\\$c" ;;
      *) out+=$c ;;
    esac
    i=$((i + 1))
  done
  printf '^%s$' "$out"
}

docs_dir=''
allowlist=''
staged=false
while (($#)); do
  case $1 in
    --allowlist)
      (($# >= 2)) || die '--allowlist needs a file'
      allowlist=$2
      shift 2
      ;;
    --staged)
      staged=true
      shift
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    -*) die "unknown option: $1" ;;
    *)
      [[ -z $docs_dir ]] || die "only one DOCS_DIR is accepted, got extra: $1"
      docs_dir=$1
      shift
      ;;
  esac
done
[[ $docs_dir != *[[:cntrl:]]* ]] || die 'DOCS_DIR must not contain control characters such as newlines'
[[ $allowlist != *[[:cntrl:]]* ]] || die '--allowlist path must not contain control characters such as newlines'
docs_dir=${docs_dir:-docs}
docs_dir=${docs_dir%/}

tmp_dir="$(mktemp -d 2>/dev/null)" || die 'cannot create a temporary directory (check TMPDIR)'
trap 'rm -rf "$tmp_dir"' EXIT
allowlist_text="$tmp_dir/allowlist"
file_list="$tmp_dir/files"

missing_allowlist_hint="Create it with one glob per line, relative to $docs_dir, for example:
  */*-spec.md        # method spec
  */experiments.md   # experiment records
  */figures/*        # figures linked by specs or records
See the repo-docs skill or init-docs-check.sh --print allowlist."

index_prefix=''
if [[ $staged == true ]]; then
  [[ -z $allowlist ]] || die '--staged reads the allowlist from the index; do not combine it with --allowlist'
  top="$(git rev-parse --show-toplevel 2>/dev/null)" ||
    die '--staged needs a git work tree; run it inside the repository'
  if [[ $docs_dir == /* ]]; then
    [[ $docs_dir == "$top" || $docs_dir == "$top"/* ]] ||
      die "docs directory is outside the repository: $docs_dir"
    raw_path=${docs_dir#"$top"}
  else
    cwd_prefix="$(git rev-parse --show-prefix)" || die 'cannot resolve the current directory in the repository'
    raw_path="$cwd_prefix/$docs_dir"
  fi
  repo_rel="$(repo_relative "$raw_path")" || die "docs directory leaves the repository: $docs_dir"
  index_prefix=${repo_rel:+$repo_rel/}
  git --literal-pathspecs -C "$top" ls-files -z --cached -- "${repo_rel:-.}" >"$file_list" ||
    die "cannot list staged files under $docs_dir"
  allowlist=":${index_prefix}.docs-allowlist"
  git -C "$top" cat-file -e "$allowlist" 2>/dev/null || die "allowlist not staged: ${index_prefix}.docs-allowlist
Stage it with git add. $missing_allowlist_hint"
  git -C "$top" cat-file blob "$allowlist" >"$allowlist_text" ||
    die "cannot read staged allowlist ${index_prefix}.docs-allowlist"
else
  [[ -d $docs_dir ]] || die "docs directory not found: $docs_dir"
  allowlist=${allowlist:-$docs_dir/.docs-allowlist}
  [[ -f $allowlist ]] || die "allowlist not found: $allowlist
$missing_allowlist_hint"
  cat <"$allowlist" >"$allowlist_text" 2>/dev/null || die "cannot read allowlist: $allowlist"
  if git -C "$docs_dir" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    git -C "$docs_dir" ls-files -z --cached --others --exclude-standard -- . >"$file_list" ||
      die "cannot list files under $docs_dir with git"
  else
    (cd "$docs_dir" && find . \( -type f -o -type l \) -print0) >"$file_list" ||
      die "cannot list files under $docs_dir"
  fi
fi

patterns=()
regexes=()
descriptions=()
while IFS= read -r line || [[ -n $line ]]; do
  line="$(trim "$line")"
  [[ -z $line || $line == '#'* ]] && continue
  pattern="$(trim "${line%%#*}")"
  description=''
  [[ $line == *'#'* ]] && description="$(trim "${line#*#}")"
  patterns+=("$pattern")
  regexes+=("$(glob_to_ere "$pattern")")
  descriptions+=("$description")
done <"$allowlist_text"

checked=0
violations=()
while IFS= read -r -d '' rel; do
  rel=${rel#./}
  rel=${rel#"$index_prefix"}
  if [[ $staged != true ]]; then
    [[ -e $docs_dir/$rel || -L $docs_dir/$rel ]] || continue
  fi
  [[ $rel == .docs-allowlist ]] && continue
  checked=$((checked + 1))
  allowed=false
  for re in ${regexes[@]+"${regexes[@]}"}; do
    if [[ $rel =~ $re ]]; then
      allowed=true
      break
    fi
  done
  [[ $allowed == true ]] || violations+=("$docs_dir/$rel")
done <"$file_list"

if ((${#violations[@]} == 0)); then
  printf 'check-docs: %d file(s) under %s/ match %s\n' "$checked" "$docs_dir" "$allowlist"
  exit 0
fi

{
  printf 'check-docs: %d file(s) under %s/ are not in %s:\n' "${#violations[@]}" "$docs_dir" "$allowlist"
  printf '%s\n' "${violations[@]}" | LC_ALL=C sort -u | sed 's/^/  /'
  printf '\nAllowed file types (patterns relative to %s/):\n' "$docs_dir"
  if ((${#patterns[@]} == 0)); then
    printf '  (none: the allowlist has no patterns)\n'
  fi
  for i in ${patterns[@]+"${!patterns[@]}"}; do
    if [[ -n ${descriptions[i]} ]]; then
      printf '  %-28s %s\n' "${patterns[i]}" "${descriptions[i]}"
    else
      printf '  %s\n' "${patterns[i]}"
    fi
  done
  printf '\nRepository docs hold only what code and git cannot tell. Move plans, discussion,\n'
  printf 'and change summaries to GitHub issues and pull requests, or extend the allowlist.\n'
} >&2
exit 1
