#!/usr/bin/env bash
set -Eeuo pipefail

usage() {
  cat <<'EOF'
Usage: issue-status.sh <issue> [--repo owner/repo] [--pr number]
       issue-status.sh --template
       issue-status.sh --check <draft-file>

Inspect a GitHub issue and its linked pull request (head branch issue-<N> by default)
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
  --pr <number>        Explicit pull request number instead of matching head issue-<N>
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
  [[ -z "$opt_check" && -z "$issue" && -z "$repo" && -z "$opt_pr" ]] ||
    die "--template cannot be combined with other arguments"
  [[ -f "$template_file" ]] || die "missing template: $template_file"
  cat "$template_file"
  exit 0
fi

if [[ -n "$opt_check" ]]; then
  [[ -z "$issue" && -z "$repo" && -z "$opt_pr" ]] ||
    die "--check cannot be combined with other arguments"
  [[ -f "$opt_check" ]] || die "issue draft file not found: $opt_check"
  python3 - "$opt_check" <<'PY'

import re, sys
from pathlib import Path

CJK_RE = re.compile(r"[\u4e00-\u9fff]")
LINK_RE = re.compile(r"\[([^\]]+)\]\([^)]+\)")
NOISE_RULES = [
    (re.compile(r"(?i)\b\d[\d,]*\s*(?:bytes?|字节)\b"), "raw byte count"),
    (re.compile(r"(?i)\b\d+\s+(?:tests?\s+)?passed\s+in\s+\d"), "raw test pass timing"),
    (re.compile(r"(?i)\bexit(?:\s+code)?\s*[=:]?\s*0\b"), "raw exit 0 status"),
    (re.compile(r"(?i)<(?:br|ul|ol|li|strong|div|span)\b"), "raw HTML layout tag"),
]
PLACEHOLDER_RE = re.compile(
    r"<(?:One short|Optional:|40-char-head-sha|Decision topic|Only uncovered|"
    r"Concrete implementation|When module|feature slice|Short reproduction|"
    r"existing contracts|explicit non-goals|Only choices)"
)
MERMAID_TYPES = (
    "flowchart", "graph", "sequenceDiagram", "stateDiagram",
    "stateDiagram-v2", "classDiagram", "erDiagram", "xychart-beta",
)
UNQUOTED_PAREN_NODE_RE = re.compile(r"\b[A-Za-z0-9_-]+\[[^\"\[\]]*[()][^\"\[\]]*\]")
HTML_TAG_RE = re.compile(r"(?i)<(?:br|ul|ol|li|strong|div|span|b|i)\b")
VERIFY_LABEL_RE = re.compile(r"^(?:verification|验证|独立验证|实测|怎么试的|怎么测的|测试)\b", re.IGNORECASE)

def strip_bullet_body(line: str) -> tuple[str, bool]:
    body = re.sub(r"^\s*-\s+", "", line)
    is_verify = False
    m = re.match(r"^\*\*([^*]+)\*\*\s*[:：]?\s*(.*)$", body)
    if m:
        is_verify = bool(VERIFY_LABEL_RE.search(m.group(1).strip()))
        body = m.group(2)
    else:
        m2 = re.match(r"^([A-Za-z\u4e00-\u9fff][A-Za-z0-9\u4e00-\u9fff /_-]{0,20})\s*[:：]\s*(.*)$", body)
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
    for start_line, lines in blocks:
        non_empty = [l.strip() for l in lines if l.strip()]
        if not non_empty:
            errors.append(f"line {start_line}: empty mermaid block")
            continue
        if not any(non_empty[0].startswith(t) for t in MERMAID_TYPES):
            errors.append(f"line {start_line}: unsupported mermaid diagram type: {non_empty[0]!r}")
        for offset, raw in enumerate(lines, start=1):
            if HTML_TAG_RE.search(raw):
                errors.append(f"line {start_line + offset}: HTML tag inside mermaid block")
            if UNQUOTED_PAREN_NODE_RE.search(raw):
                errors.append(f"line {start_line + offset}: quote mermaid node labels containing parentheses")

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

for lineno, raw in enumerate(lines, start=1):
    fm = re.match(r"^[ \t]*(`{3,}|~{3,})(.*)$", raw)
    if fm:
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
    hm = re.match(r"^##\s+(.+?)\s*$", raw)
    if hm:
        section = hm.group(1)
        if section.startswith("Task:"):
            has_task_heading = True
        else:
            seen_sections.add(section)
        continue
    if PLACEHOLDER_RE.search(raw):
        errors.append(f"line {lineno}: unfilled template placeholder")
    for pat, desc in NOISE_RULES:
        if pat.search(raw):
            errors.append(f"line {lineno}: forbidden {desc}")
    if section == "Goal" and re.match(r"^\s*-\s+", raw):
        goal_bullets += 1
        check_bullet_length(lineno, raw, False, errors)
    elif section == "Verification" and re.match(r"^\s*-\s+", raw):
        verify_bullets += 1
        check_bullet_length(lineno, raw, True, errors)
    elif section.startswith("Task:") and re.match(r"^\s*-\s+\[[ xX]\]\s+\S", raw):
        task_items += 1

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
  pr_list_json="$(gh pr list -R "$repo" --head "issue-$issue" --state all --json number,state,updatedAt)" ||
    die "cannot list pull requests for issue-$issue in $repo"
  pr_number="$(jq -r '
    def rank:
      if .state == "OPEN" then 3
      elif .state == "MERGED" then 2
      else 1
      end;
    if length == 0 then ""
    else (sort_by([rank, (.updatedAt // ""), .number]) | last | .number | tostring)
    end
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
