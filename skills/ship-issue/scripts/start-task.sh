#!/usr/bin/env bash
set -Eeuo pipefail

usage() {
  cat <<'EOF'
Usage: start-task.sh [<issue>] --branch <topic> [--repo owner/repo] [--base branch] [--dir path]
       start-task.sh --template
       start-task.sh --check <pr-body-file>

Run from a checkout of the target repository. Issue delivery requires an OPEN,
non-[RFC] issue with no unresolved [STOP-THE-LINE] before fetching. Omit --branch
only to resume an existing issue-<N> branch. Both modes fetch the matching remote,
create or reuse a worktree and refuse to overwrite a behind or diverged branch.
Prints repo, remote, base, merge_base, branch, worktree and, for Issue delivery,
issue_title and the issue body. Never edits an Issue.

Options:
  --branch <topic>     English type-feature-slug, e.g. fix-archive or fix-archive-42 for #42
  --repo <owner/name>  Target repository (default: resolved by gh here)
  --base <branch>      Base branch on the matched remote (default: remote HEAD / default branch)
  --dir <path>         Assigned worktree path; existing type/slug checkouts can be resumed
  --template           Print the pull request body template verbatim and exit
  --check <file>       Validate a PR body draft for length, structure, noise, and Mermaid safety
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
branch=""
repo=""
opt_base=""
opt_dir=""
opt_template=false
has_check=false
opt_check=""

while (($#)); do
  case "$1" in
    --branch)
      [[ -z "$branch" ]] || die "--branch may be specified only once"
      [[ -n "${2:-}" ]] || die "--branch requires a value"
      branch="$2"
      shift 2
      ;;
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
    --check)
      (($# >= 2)) || die "--check requires a file path"
      [[ -n "${2//[[:space:]]/}" ]] || die "--check requires a non-empty file path"
      has_check=true
      opt_check="$2"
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

if [[ "$opt_template" == true ]]; then
  [[ "$has_check" == false && -z "$issue" && -z "$branch" && -z "$repo" && -z "$opt_base" && -z "$opt_dir" ]] ||
    die "--template cannot be combined with other arguments"
  [[ -f "$template_file" ]] || die "missing template: $template_file"
  cat "$template_file"
  exit 0
fi

if [[ "$has_check" == true ]]; then
  [[ -z "$issue" && -z "$branch" && -z "$repo" && -z "$opt_base" && -z "$opt_dir" ]] ||
    die "--check cannot be combined with other arguments"
  [[ -f "$opt_check" ]] || die "PR body file not found: $opt_check"
  python3 - "$opt_check" <<'PY'

import re, sys
from pathlib import Path

CJK_RE = re.compile(r"[\u4e00-\u9fff]")
LINK_RE = re.compile(r"\[([^\]]+)\]\([^)]+\)")
INLINE_CODE_RE = re.compile(r"(`+)(?!`)(.+?)(?<!`)\1(?!`)")
NOISE_RULES = [
    (re.compile(r"(?i)(?<![A-Za-z0-9])\d[\d,]*\s*(?:bytes?(?![A-Za-z0-9])|字节)"), "raw byte count"),
    (
        re.compile(
            r"(?i)(?<![A-Za-z0-9])\d+\s+(?:(?:unit|integration|regression|e2e|smoke)\s+)?"
            r"(?:tests?|test\s+cases?|cases?|specs?|checks?|assertions?)\s+passed(?![A-Za-z0-9])"
        ),
        "raw test pass count",
    ),
    (
        re.compile(
            r"(?i)(?<!HTTP\s)(?<!status\s)(?<!code\s)(?<!error\s)(?<![A-Za-z0-9])\d+\s+passed"
            r"(?![A-Za-z0-9]|\s+(?:through|to|into|as|down|back|along|by|over|on|from|out|up|off|around|the|an?|its|their|our|this|that)\b|\s+in\s+(?!\d))"
        ),
        "raw test pass count",
    ),
    (
        re.compile(
            r"(?<![A-Za-z0-9])\d+\s*(?:个|条|项|组)?\s*"
            r"(?:(?:单元|集成|回归|端到端)?测试(?:用例)?|用例|单测)\s*(?:全部|均|都)?\s*通过"
        ),
        "raw test pass count",
    ),
    (re.compile(r"(?i)(?<![A-Za-z0-9])exit(?:\s+code)?\s*[=:]?\s*0(?![A-Za-z0-9])"), "raw exit 0 status"),
]
HTML_LAYOUT_RE = re.compile(
    r"(?i)</?(?:p|br|ul|ol|li|strong|em|b|i|div|span|table|tr|td|th|h[1-6]|details|summary)(?:\s[^>]*)?/?>"
)
PLACEHOLDER_RE = re.compile(
    r"(?:Closes #<issue>|N/A — <reason>|<module/file>|"
    r"<(?:One short|Optional:|40-char-head-sha|Decision topic|Only uncovered|"
    r"Concrete implementation|When module|feature slice|Short reproduction|"
    r"existing contracts|explicit non-goals|Only choices))"
)
MERMAID_HEADER_RE = re.compile(
    r"^(?:flowchart|graph|sequenceDiagram|stateDiagram-v2|stateDiagram|classDiagram|erDiagram|xychart-beta)(?:\s|$)"
)
MERMAID_HTML_RE = re.compile(r"(?i)</?(?:p|br|ul|ol|li|strong|em|b|i|div|span|table|tr|td|th|h[1-6])\b")
VERIFY_LABEL_RE = re.compile(r"^(?:verification|验证|独立验证|实测|怎么试的|怎么测的|测试)\b", re.IGNORECASE)
BULLET_START_RE = re.compile(r"^\s*-\s+")
BLOCK_BREAK_RE = re.compile(
    r"^(?:#{1,6}\s+|\s*(?:---+|\*\*\*+|___+)\s*$|\s*>|\s*\||\s*(?:[-*+]|\d+\.)\s+|\*\*[^*]+\*\*\s*[:：])"
)

MERMAID_SKIP_KW = {"subgraph", "end", "direction", "style", "classdef", "class", "click", "linkstyle"}
MERMAID_SHAPES = (
    ("[[", "]]"),
    ("([", "])"),
    ("[(", ")]"),
    ("[/", "/]"),
    ("[\\", "\\]"),
    ("(((", ")))"),
    ("((", "))"),
    ("{{", "}}"),
    ("[", "]"),
    ("(", ")"),
    ("{", "}"),
)

def has_unquoted_mermaid_node(line: str) -> bool:
    s = line.split("%%", 1)[0].strip()
    if not s:
        return False
    first = s.split(None, 1)[0].lower()
    if first in ("classdef", "style", "linkstyle", "click", "direction", "class", "end"):
        return False
    i = 0
    n = len(s)
    while i < n:
        ch = s[i]
        if ch == '"':
            i += 1
            while i < n:
                if s[i] == "\\" and i + 1 < n:
                    i += 2
                    continue
                if s[i] == '"':
                    i += 1
                    break
                i += 1
            continue
        if ch.isalnum() or ch in "_-":
            start = i
            while i < n and (s[i].isalnum() or s[i] in "_-"):
                i += 1
            ident = s[start:i]
            if ident.lower() in MERMAID_SKIP_KW:
                continue
            matched = None
            for op, cl in MERMAID_SHAPES:
                if s.startswith(op, i):
                    matched = (op, cl)
                    break
            if not matched:
                continue
            op, cl = matched
            i += len(op)
            while i < n and s[i].isspace():
                i += 1
            if i >= n or s[i] != '"':
                return True
            i += 1
            closed_quote = False
            while i < n:
                if s[i] == "\\" and i + 1 < n:
                    i += 2
                    continue
                if s[i] == '"':
                    i += 1
                    closed_quote = True
                    break
                i += 1
            if not closed_quote:
                return True
            while i < n and s[i].isspace():
                i += 1
            if not s.startswith(cl, i):
                return True
            i += len(cl)
            continue
        i += 1
    return False

def join_wrapped(chunks: list[str]) -> str:
    out = chunks[0]
    for nxt in chunks[1:]:
        part = nxt.strip()
        if out and part and CJK_RE.search(out[-1]) and CJK_RE.search(part[0]):
            out += part
        elif part:
            out += " " + part
    return out

def check_noise(lineno: int, text: str, errors: list[str]) -> None:
    plain = re.sub(r"[`*_]", "", text)
    for pat, desc in NOISE_RULES:
        if pat.search(plain):
            errors.append(f"line {lineno}: forbidden {desc}")
    if HTML_LAYOUT_RE.search(INLINE_CODE_RE.sub(" ", text)):
        errors.append(f"line {lineno}: forbidden raw HTML layout tag")

def strip_bullet_body(line: str) -> tuple[str, bool]:
    body = re.sub(r"^\s*-\s+", "", line)
    is_verify = False
    m = re.match(r"^\*\*([^*]{1,30}?)\s*[:：]\*\*\s*(.+)$", body) or re.match(
        r"^\*\*([^*]{1,30}?)\*\*\s*[:：]\s*(.+)$", body
    )
    if m:
        is_verify = bool(VERIFY_LABEL_RE.search(m.group(1).strip()))
        body = m.group(2)
    else:
        m2 = re.match(r"^([A-Za-z\u4e00-\u9fff][A-Za-z0-9\u4e00-\u9fff /_-]{0,20})\s*[:：]\s*(.+)$", body)
        if m2 and VERIFY_LABEL_RE.search(m2.group(1).strip()):
            is_verify = True
            body = m2.group(2)
    body = LINK_RE.sub(r"\1", body)
    body = re.sub(r"[`*_]", "", body).strip()
    return body, is_verify

def check_bullet_length(lineno: int, line: str, force_verify: bool, errors: list[str]) -> None:
    body, is_verify = strip_bullet_body(line)
    verify = force_verify or is_verify
    if not body:
        return
    if CJK_RE.search(body):
        limit = 75 if verify else 80
        if len(body) > limit:
            kind = "verification" if verify else "summary"
            errors.append(f"line {lineno}: {kind} bullet too long ({len(body)} > {limit} chars)")
    else:
        words = len(body.split())
        limit = 35 if verify else 40
        if words > limit:
            kind = "verification" if verify else "summary"
            errors.append(f"line {lineno}: {kind} bullet too long ({words} > {limit} words)")

def check_mermaid(blocks: list[tuple[int, list[str]]], errors: list[str]) -> None:
    if len(blocks) > 1:
        errors.append(f"at most one mermaid diagram allowed (found {len(blocks)})")
    for start_line, lines in blocks:
        non_empty = [l.strip() for l in lines if l.strip()]
        if not non_empty:
            errors.append(f"line {start_line}: empty mermaid block")
            continue
        if not MERMAID_HEADER_RE.match(non_empty[0]):
            errors.append(f"line {start_line}: unsupported mermaid diagram type: {non_empty[0]!r}")
        is_graph = non_empty[0].split()[0] in ("flowchart", "graph")
        for offset, raw in enumerate(lines, start=1):
            if MERMAID_HTML_RE.search(raw):
                errors.append(f"line {start_line + offset}: HTML tag inside mermaid block")
            if is_graph and has_unquoted_mermaid_node(raw):
                errors.append(f"line {start_line + offset}: quote mermaid node labels")

path = Path(sys.argv[1])
lines = path.read_text(encoding="utf-8").splitlines()
errors: list[str] = []
section = ""
in_fence = False
fence_char = ""
fence_len = 0
in_mermaid = False
mermaid_start = 0
mermaid_lines: list[str] = []
mermaid_blocks: list[tuple[int, list[str]]] = []
seen_sections: set[str] = set()
summary_bullets = 0
has_sha = False
has_checks = False
active_bullet: tuple[int, str, list[str]] | None = None

def flush_bullet() -> None:
    global active_bullet
    if active_bullet is None:
        return
    lineno, sec, chunks = active_bullet
    active_bullet = None
    joined = join_wrapped(chunks)
    check_noise(lineno, joined, errors)
    if sec == "Summary":
        check_bullet_length(lineno, joined, False, errors)

for lineno, raw in enumerate(lines, start=1):
    fm = re.match(r"^[ \t]*(`{3,}|~{3,})(.*)$", raw)
    if fm:
        flush_bullet()
        marker, info = fm.group(1), fm.group(2).strip().lower()
        if not in_fence:
            in_fence, fence_char, fence_len = True, marker[0], len(marker)
            if info == "mermaid":
                in_mermaid, mermaid_start, mermaid_lines = True, lineno, []
        elif marker[0] == fence_char and len(marker) >= fence_len and not info:
            if in_mermaid:
                mermaid_blocks.append((mermaid_start, mermaid_lines))
                in_mermaid = False
            in_fence = False
        continue
    if in_fence:
        if in_mermaid:
            mermaid_lines.append(raw)
        continue
    if PLACEHOLDER_RE.search(raw):
        errors.append(f"line {lineno}: unfilled template placeholder")
    hm = re.match(r"^##\s+(.+?)\s*$", raw)
    if hm:
        flush_bullet()
        section = hm.group(1)
        seen_sections.add(section)
        continue
    if not raw.strip():
        flush_bullet()
        continue
    if section == "Gates":
        flush_bullet()
        check_noise(lineno, raw, errors)
        if re.search(r"Head SHA:\s*(?:`[0-9a-fA-F]{40}`|[0-9a-fA-F]{40})(?:\s|$)", raw):
            has_sha = True
        if re.search(r"Repo checks:\s*\S+", raw):
            has_checks = True
        continue
    if BULLET_START_RE.match(raw):
        flush_bullet()
        if section == "Summary":
            summary_bullets += 1
        active_bullet = (lineno, section, [raw.rstrip()])
        continue
    if active_bullet is not None:
        if BLOCK_BREAK_RE.match(raw):
            flush_bullet()
        else:
            active_bullet[2].append(raw.strip())
            continue
    check_noise(lineno, raw, errors)
flush_bullet()

if in_fence:
    errors.append("unterminated fenced code block")
for req in ("Summary", "Gates", "Risks / Not Proven"):
    if req not in seen_sections:
        errors.append(f"missing required section: ## {req}")
if "Summary" in seen_sections and summary_bullets == 0:
    errors.append("## Summary must include at least one decision bullet")
if "Gates" in seen_sections:
    if not has_sha:
        errors.append("## Gates missing 40-char Head SHA")
    if not has_checks:
        errors.append("## Gates missing Repo checks status")
check_mermaid(mermaid_blocks, errors)
if errors:
    for err in errors:
        print(f"[FAIL] {err}", file=sys.stderr)
    sys.exit(1)
print(f"[OK] PR body check passed: {path}")
PY
  exit 0
fi

if [[ -n "$issue" && ! "$issue" =~ ^[1-9][0-9]*$ ]]; then
  die "a positive issue number is required"
fi
if [[ -z "$branch" ]]; then
  [[ -n "$issue" ]] || die "a topic branch is required; pass --branch"
  branch="issue-$issue"
else
  [[ ! "$branch" =~ ^issue-[0-9]+$ ]] || die "pass the issue number instead of --branch $branch"
  separator=-
  if [[ -n "$opt_dir" ]]; then separator='[-/]'; fi
  [[ "$branch" =~ ^[a-z]+${separator}[a-z][a-z0-9]*(-[a-z0-9]+)*$ ]] ||
    die "invalid branch name: $branch; use type-feature-slug"
  if [[ -n "$issue" ]]; then
    [[ "$branch" == *-"$issue" ]] || die "the branch for issue #$issue must end in -$issue"
  elif [[ "$branch" =~ -[0-9]+$ ]]; then
    die "a numeric branch suffix requires an issue number"
  fi
fi

git rev-parse --git-dir >/dev/null 2>&1 || die "not inside a git repository"

if [[ -z "$repo" ]]; then
  repo="$(gh repo view --json nameWithOwner --jq .nameWithOwner)" ||
    die "cannot resolve the GitHub repository; pass --repo"
fi
repo_name="${repo##*/}"

if [[ -n "$issue" ]]; then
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
              | capture("^\\[(?<m>STOP-THE-LINE|RESOLVED|CONFIRMED)\\](?:\\s|$)").m)
        | (.[-1] // "")) as $m
      | if $m == "STOP-THE-LINE" then
          error("issue #\($issue) in \($repo) has an open [STOP-THE-LINE]; resolve it via /plan-issue before starting a task")
        else
          "issue_title=\($title)" +
          ((.body // "" | gsub("\r"; "")) as $b |
            if $b == "" then ""
            else "\nissue_body:\n" + ($b | split("\n") | map("  " + .) | join("\n"))
            end)
        end
    end
' <<<"$issue_json")" || exit 1
fi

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

refs="$(git ls-remote --symref "$remote" HEAD "refs/heads/$branch")" ||
  die "cannot read remote refs from $remote"
default_base=""
tracking="refs/remotes/$remote"
remote_branch=""
while read -r object ref symref; do
  if [[ "$object" == ref: && "$symref" == HEAD ]]; then
    default_base="${ref#refs/heads/}"
  elif [[ "$ref" == "refs/heads/$branch" ]]; then
    remote_branch="$tracking/$branch"
  fi
done <<<"$refs"
if [[ -z "$default_base" ]]; then
  default_base="$(gh repo view "$repo" --json defaultBranchRef --jq .defaultBranchRef.name)" ||
    die "cannot resolve the default branch of $repo"
fi
base="${opt_base:-$default_base}"
git check-ref-format "refs/heads/$base" || die "invalid base branch: $base"
[[ "$branch" != "$base" && "$branch" != "$default_base" ]] ||
  die "'$branch' is not a topic branch"

refspecs=("+refs/heads/$base:$tracking/$base")
if [[ -n "$remote_branch" ]]; then
  refspecs+=("+refs/heads/$branch:$remote_branch")
fi
git fetch --quiet --no-tags "$remote" "${refspecs[@]}" || die "cannot fetch $base and task refs from $remote"
base_commit="$(git rev-parse --verify "$tracking/$base^{commit}")"

checked_out_at=""
if git show-ref --verify --quiet "refs/heads/$branch"; then
  branch_ref="refs/heads/$branch"
  checked_out_at="$(git for-each-ref --format='%(worktreepath)' "$branch_ref")"
else
  branch_ref="$remote_branch"
  if [[ -z "$branch_ref" && "$branch" == "issue-$issue" ]]; then
    die "a new Issue branch requires --branch type-feature-slug-$issue"
  fi
fi

if [[ "$branch_ref" == refs/heads/* && -n "$remote_branch" ]] &&
  ! git merge-base --is-ancestor "$remote_branch" "$branch_ref"; then
  read -r ahead behind < <(git rev-list --left-right --count "$branch_ref...$remote_branch")
  die "local branch '$branch' is $ahead ahead and $behind behind ${remote_branch#refs/remotes/}; integrate the remote commits yourself, then rerun"
fi

worktree_root="$HOME/worktrees/$repo_name"
if [[ -n "$opt_dir" ]]; then
  [[ ! "$opt_dir" =~ [[:cntrl:]] ]] || die "worktree path contains a control character"
  worktree="$(python3 -c 'import os, sys; print(os.path.realpath(os.path.expanduser(sys.argv[1])))' "$opt_dir")"
elif [[ "$branch" == "issue-$issue" && "$checked_out_at" == "$worktree_root/"* ]]; then
  worktree="$checked_out_at"
else
  worktree="$worktree_root/$branch"
fi
[[ ! "$worktree" =~ [[:cntrl:]] ]] || die "worktree path contains a control character"
parent="$(dirname "$worktree")"
while [[ ! -e "$parent" ]]; do
  parent="$(dirname "$parent")"
done
if git -C "$parent" rev-parse --git-dir >/dev/null 2>&1; then
  die "$worktree is inside a Git checkout; pass --dir with a separate location"
fi

if [[ "$branch" == */* || -e "$worktree" ]]; then
  root="$(git -C "$worktree" rev-parse --show-toplevel 2>/dev/null)" || die "$worktree is not a worktree"
  common="$(git rev-parse --path-format=absolute --git-common-dir)"
  target_common="$(git -C "$worktree" rev-parse --path-format=absolute --git-common-dir)"
  [[ "$worktree" -ef "$root" && "$worktree" -ef "$checked_out_at" && "$common" -ef "$target_common" &&
     "$(git -C "$worktree" branch --show-current)" == "$branch" ]] ||
    die "$worktree is not the expected '$branch' worktree of this repository"
  info "reusing worktree: $worktree"
else
  [[ -z "$checked_out_at" ]] || die "branch '$branch' is already checked out at $checked_out_at; pass --dir $checked_out_at"
  mkdir -p "$(dirname "$worktree")"
  if [[ "$branch_ref" == refs/heads/* ]]; then
    git worktree add --quiet "$worktree" "$branch"
    info "checked out existing branch $branch at $worktree"
  elif [[ -n "$branch_ref" ]]; then
    git -c branch.autoSetupMerge=true worktree add --quiet -b "$branch" "$worktree" "$branch_ref"
    info "checked out ${branch_ref#refs/remotes/} at $worktree"
  else
    git worktree add --quiet --no-track -b "$branch" "$worktree" "$base_commit"
    info "created branch $branch from $remote/$base at $worktree"
  fi
fi

merge_base="$(git -C "$worktree" merge-base "$tracking/$base" HEAD)" ||
  die "branch '$branch' shares no common ancestor with $remote/$base"

printf 'repo=%s\nremote=%s\nbase=%s\nmerge_base=%s\nbranch=%s\nworktree=%s\n' \
  "$repo" "$remote" "$base" "$merge_base" "$branch" "$worktree"
if [[ -n "$issue" ]]; then
  printf '%s\n' "$issue_payload"
fi
