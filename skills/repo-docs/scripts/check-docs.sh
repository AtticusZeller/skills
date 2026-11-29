#!/usr/bin/env bash
# Fail when a documentation directory holds a file that its allowlist does not permit.
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: check-docs.sh [--allowlist FILE] [DOCS_DIR]

Checks every file under DOCS_DIR (default: docs) against the glob patterns in
the allowlist (default: DOCS_DIR/.docs-allowlist). Inside a git work tree only
files git would track are checked (tracked, or untracked and not ignored).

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
while (($#)); do
  case $1 in
    --allowlist)
      (($# >= 2)) || die '--allowlist needs a file'
      allowlist=$2
      shift 2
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
docs_dir=${docs_dir:-docs}
docs_dir=${docs_dir%/}
allowlist=${allowlist:-$docs_dir/.docs-allowlist}

[[ -d $docs_dir ]] || die "docs directory not found: $docs_dir"
[[ -f $allowlist ]] || die "allowlist not found: $allowlist
Create it with one glob per line, relative to $docs_dir, for example:
  *-spec.md          # method spec
  experiments.md     # experiment records
See the repo-docs skill, references/check-docs.md."

patterns=()
regexes=()
descriptions=()
while IFS= read -r line || [[ -n $line ]]; do
  line="${line#"${line%%[![:space:]]*}"}"
  [[ -z $line || $line == '#'* ]] && continue
  pattern=${line%%[[:space:]]*}
  description=''
  if [[ $line == *'#'* ]]; then
    description=${line#*#}
    description="${description#"${description%%[![:space:]]*}"}"
  fi
  patterns+=("$pattern")
  regexes+=("$(glob_to_ere "$pattern")")
  descriptions+=("$description")
done <"$allowlist"

list_files() {
  if git -C "$docs_dir" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    git -C "$docs_dir" ls-files -z --cached --others --exclude-standard -- .
  else
    (cd "$docs_dir" && find . \( -type f -o -type l \) -print0) |
      while IFS= read -r -d '' path; do printf '%s\0' "${path#./}"; done
  fi
}

checked=0
violations=()
while IFS= read -r -d '' rel; do
  [[ -e $docs_dir/$rel || -L $docs_dir/$rel ]] || continue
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
done < <(list_files)

if ((${#violations[@]} == 0)); then
  printf 'check-docs: %d file(s) under %s/ match %s\n' "$checked" "$docs_dir" "$allowlist"
  exit 0
fi

{
  printf 'check-docs: %d file(s) under %s/ are not in %s:\n' "${#violations[@]}" "$docs_dir" "$allowlist"
  printf '%s\n' "${violations[@]}" | LC_ALL=C sort | sed 's/^/  /'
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
