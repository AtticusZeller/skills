#!/usr/bin/env bash
set -Eeuo pipefail

usage() {
  cat <<'EOF'
Usage: issue-status.sh <issue> [--repo owner/repo] [--pr number]
       issue-status.sh --template
       issue-status.sh --check <draft-file>

Inspect a GitHub issue and its linked pull request (including legacy issue-<N> heads)
read-only and print key=value handoff fields. next_role reports routing, not authorization.

Output fields:
  repo, issue, issue_state, stop_the_line (none|open),
  pr_number, pr_state, pr_draft, pr_head_sha,
  ci (none|pending|fail|pass), verdict, verdict_sha, verdict_patch_id,
  verdict_matches_head (yes|no),
  next_role (coordinator|owner|verifier|human-merge|done)

Marker conventions (first non-empty line of non-minimized comments):
  Issue comments:
    [STOP-THE-LINE]      Unresolved blocker routes to the coordinator
    [RESOLVED]           Prior blocker resolved (legacy [CONFIRMED] also clears a stop)
  PR comments or reviews:
    [VERDICT: PASS] | [VERDICT: PASS+NOTES] | [VERDICT: FAIL]
    accompanied by metadata lines:
      - head_sha: `<sha>`
      - patch_id: `<patch-id>`

Options:
  --repo <owner/name>  Repository of the issue (default: resolved by gh in current repo)
  --pr <number>        Explicit pull request number instead of automatic discovery
  --template           Print the contract issue template verbatim and exit
  --check <file>       Validate an issue draft for length, structure, noise, and Mermaid safety
  -h, --help           Show this help
EOF
}

die() {
  printf '[ERROR] %s\n' "$*" >&2
  exit 1
}

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
template_file="$script_dir/../assets/issue.template.md"

issue=""
repo=""
opt_pr=""
opt_template=false
has_check=false
opt_check=""

while (($#)); do
  case "$1" in
    --repo | --pr)
      (($# >= 2)) || die "$1 requires a value"
      case "$1" in
        --repo) repo="$2" ;;
        --pr) opt_pr="$2" ;;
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
  [[ "$has_check" == false && -z "$issue" && -z "$repo" && -z "$opt_pr" ]] ||
    die "--template cannot be combined with other arguments"
  [[ -f "$template_file" ]] || die "missing template: $template_file"
  cat "$template_file"
  exit 0
fi

if [[ "$has_check" == true ]]; then
  [[ -z "$issue" && -z "$repo" && -z "$opt_pr" ]] ||
    die "--check cannot be combined with other arguments"
  [[ -f "$opt_check" ]] || die "issue draft file not found: $opt_check"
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
has_task_heading = False
task_items = 0
verify_bullets = 0
goal_bullets = 0
active_bullet: tuple[int, str, list[str]] | None = None

def flush_bullet() -> None:
    global active_bullet
    if active_bullet is None:
        return
    lineno, sec, chunks = active_bullet
    active_bullet = None
    joined = join_wrapped(chunks)
    check_noise(lineno, joined, errors)
    if sec == "Goal":
        check_bullet_length(lineno, joined, False, errors)
    elif sec == "Verification":
        check_bullet_length(lineno, joined, True, errors)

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
        if section.startswith("Task:"):
            has_task_heading = True
        else:
            seen_sections.add(section)
        continue
    if not raw.strip():
        flush_bullet()
        continue
    if BULLET_START_RE.match(raw):
        flush_bullet()
        if section == "Goal":
            goal_bullets += 1
        elif section == "Verification":
            verify_bullets += 1
        elif section.startswith("Task:") and re.match(r"^\s*-\s+\[[ xX]\]\s+\S", raw):
            task_items += 1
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
for req in ("Goal", "Boundaries", "Verification"):
    if req not in seen_sections:
        errors.append(f"missing required section: ## {req}")
if not has_task_heading:
    errors.append("missing required section: ## Task: <goal>")
if "Goal" in seen_sections and goal_bullets == 0:
    errors.append("## Goal must include at least one bullet")
if "Verification" in seen_sections and verify_bullets == 0:
    errors.append("## Verification must include at least one bullet")
if has_task_heading and task_items == 0:
    errors.append("## Task must include at least one checklist item")
check_mermaid(mermaid_blocks, errors)
if errors:
    for err in errors:
        print(f"[FAIL] {err}", file=sys.stderr)
    sys.exit(1)
print(f"[OK] issue draft check passed: {path}")
PY
  exit 0
fi

[[ "$issue" =~ ^[0-9]+$ ]] || {
  usage >&2
  die "an issue number is required"
}
if [[ -n "$opt_pr" && ! "$opt_pr" =~ ^[0-9]+$ ]]; then
  die "--pr must be a pull request number"
fi

command -v gh >/dev/null 2>&1 || die "gh CLI is required"
command -v jq >/dev/null 2>&1 || die "jq is required"

if [[ -z "$repo" ]]; then
  repo="$(gh repo view --json nameWithOwner --jq .nameWithOwner)" ||
    die "cannot resolve the GitHub repository; pass --repo"
fi

issue_json="$(gh issue view "$issue" -R "$repo" --json number,title,state,body,comments)" ||
  die "cannot read issue #$issue in $repo"

jq -e '.state == "OPEN" or .state == "CLOSED"' <<<"$issue_json" >/dev/null ||
  die "missing or invalid issue state for #$issue in $repo"
issue_title="$(jq -r '.title // ""' <<<"$issue_json")"
if jq -en --arg t "$issue_title" '($t | gsub("^\\s+"; "") | test("^\\[RFC(?:\\s*/\\s*[^\\]]+)?\\](?:\\s|$)"; "i"))' >/dev/null; then
  die "issue #$issue in $repo has an [RFC] title ('$issue_title'); design/roadmap/tracking RFCs belong to /design-rfc, not /plan-issue. Split it into single-owner implementation issue(s) without an [RFC] prefix."
fi

pr_number="$opt_pr"
if [[ -z "$pr_number" ]]; then
  pr_list_json="$(gh api graphql -f owner="${repo%/*}" -f name="${repo##*/}" \
    -F issue="$issue" -f legacy="issue-$issue" -F query=@- <<'GRAPHQL'
    query($owner: String!, $name: String!, $issue: Int!, $legacy: String!) {
      repository(owner: $owner, name: $name) {
        issue(number: $issue) {
          closedByPullRequestsReferences(first: 100, includeClosedPrs: true) {
            nodes { number state updatedAt repository { nameWithOwner } }
          }
        }
        legacy: pullRequests(headRefName: $legacy, first: 100, orderBy: {field: UPDATED_AT, direction: DESC}) {
          nodes { number state updatedAt }
        }
      }
    }
GRAPHQL
  )" || die "cannot find pull requests for #$issue in $repo"
  pr_number="$(jq -r --arg repo "$repo" '
    def rank:
      if .state == "OPEN" then 3
      elif .state == "MERGED" then 2
      else 1
      end;
    .data.repository
    | (.issue.closedByPullRequestsReferences.nodes
       | map(select((.repository.nameWithOwner | ascii_downcase) == ($repo | ascii_downcase)))) as $linked
    | if ($linked | length) > 0 then $linked else .legacy.nodes end
    | max_by([rank, (.updatedAt // ""), .number]) | .number // ""
  ' <<<"$pr_list_json")"
fi

if [[ -n "$pr_number" ]]; then
  pr_json="$(gh pr view "$pr_number" -R "$repo" --json number,state,isDraft,headRefOid,statusCheckRollup,comments,reviews)" ||
    die "cannot read pull request #$pr_number in $repo"
else
  pr_json="null"
fi

jq -rn --arg repo "$repo" --argjson issue "$issue_json" --argjson pr "$pr_json" '
  def lines:
    (. // "") | gsub("\r"; "") | split("\n");

  def first_line:
    lines
    | map(gsub("^\\s+|\\s+$"; ""))
    | map(select(length > 0))
    | (.[0] // "");

  def check_bucket:
    if (.__typename // "") == "StatusContext" or ((has("status") | not) and has("state")) then
      if .state == "SUCCESS" then "pass"
      elif (.state == "PENDING" or .state == "EXPECTED") then "pending"
      else "fail"
      end
    else
      if (.status // "") != "COMPLETED" then "pending"
      elif ((.conclusion // "") | IN("SUCCESS", "NEUTRAL", "SKIPPED")) then "pass"
      else "fail"
      end
    end;

  def extract_verdict:
    (first_line) as $fl
    | if ($fl | test("^\\[VERDICT:\\s*(PASS\\+NOTES|PASS|FAIL)\\](?:\\s|$)")) then
        ($fl | capture("^\\[VERDICT:\\s*(?<v>PASS\\+NOTES|PASS|FAIL)\\](?:\\s|$)").v) as $v
        | (lines | map(gsub("^\\s+|\\s+$"; ""))) as $ls
        | ($ls | map(select(test("^-?\\s*head_sha:\\s*`?[0-9a-fA-F]{7,40}`?$")) | capture("^-?\\s*head_sha:\\s*`?(?<sha>[0-9a-fA-F]{7,40})`?$").sha | ascii_downcase) | (.[0] // "none")) as $sha
        | ($ls | map(select(test("^-?\\s*patch_id:\\s*`?[0-9a-fA-F]{40}`?$")) | capture("^-?\\s*patch_id:\\s*`?(?<pid>[0-9a-fA-F]{40})`?$").pid | ascii_downcase) | (.[0] // "none")) as $pid
        | { verdict: $v, sha: $sha, patch_id: $pid }
      else
        empty
      end;

  $issue.state as $issue_state
  | (($issue.comments // [])
      | map(select((.isMinimized // false) | not))
      | sort_by(.createdAt // "")
      | map(.body | first_line | capture("^\\[(?<m>STOP-THE-LINE|RESOLVED|CONFIRMED)\\](?:\\s|$)").m)
      | if last == "STOP-THE-LINE" then "open" else "none" end) as $stop_the_line

  | (if $pr == null then "none" else ($pr.number | tostring) end) as $pr_number
  | (if $pr == null then "none" else ($pr.state // "none") end) as $pr_state
  | (if $pr == null then "none" elif $pr.isDraft then "true" else "false" end) as $pr_draft
  | (if $pr == null then "none" else ($pr.headRefOid // "none") end) as $pr_head_sha
  | (if $pr == null then "none"
     else
       (($pr.statusCheckRollup // []) | map(check_bucket)) as $buckets
       | if ($buckets | length) == 0 then "none"
         elif ($buckets | any(. == "fail")) then "fail"
         elif ($buckets | any(. == "pending")) then "pending"
         else "pass"
         end
     end) as $ci
  | (if $pr == null then null
     else
       (
         (($pr.comments // [])
           | map(select((.isMinimized // false) | not))
           | map({ ts: (.createdAt // ""), body: (.body // "") }))
         +
         (($pr.reviews // [])
           | map(select((.state // "") != "PENDING" and ((.body // "") | length) > 0))
           | map({ ts: (.submittedAt // ""), body: (.body // "") }))
       )
       | sort_by(.ts)
       | map(.body | extract_verdict)
       | (.[-1] // null)
     end) as $last_verdict
  | (if $last_verdict == null then "none" else $last_verdict.verdict end) as $verdict
  | (if $last_verdict == null then "none" else $last_verdict.sha end) as $verdict_sha
  | (if $last_verdict == null then "none" else $last_verdict.patch_id end) as $verdict_patch_id
  | (if ($verdict != "none" and $verdict_sha != "none" and $pr_head_sha != "none"
         and (($pr_head_sha | ascii_downcase) | startswith($verdict_sha)))
     then "yes" else "no" end) as $verdict_matches_head

  | (if ($issue_state == "CLOSED" or $pr_state == "MERGED") then "done"
     elif $stop_the_line == "open" then "coordinator"
     elif $pr_state != "OPEN" then "owner"
     elif $pr_draft == "true" then "owner"
     elif ($ci == "fail" or $ci == "pending") then "owner"
     elif ($verdict == "none" or $verdict_matches_head == "no") then "verifier"
     elif $verdict == "FAIL" then "owner"
     else "human-merge"
     end) as $next_role

  | [
      "repo=\($repo)",
      "issue=\($issue.number)",
      "issue_state=\($issue_state)",
      "stop_the_line=\($stop_the_line)",
      "pr_number=\($pr_number)",
      "pr_state=\($pr_state)",
      "pr_draft=\($pr_draft)",
      "pr_head_sha=\($pr_head_sha)",
      "ci=\($ci)",
      "verdict=\($verdict)",
      "verdict_sha=\($verdict_sha)",
      "verdict_patch_id=\($verdict_patch_id)",
      "verdict_matches_head=\($verdict_matches_head)",
      "next_role=\($next_role)"
    ] | join("\n")
'
