#!/usr/bin/env bash
set -Eeuo pipefail

usage() {
  cat <<'EOF'
Usage: issue-status.sh <issue> [--repo owner/repo] [--pr number]
       issue-status.sh --template

Inspect a GitHub issue and its linked pull request (head branch issue-<N> by default)
read-only and print key=value handoff fields, including next_role=.

Output fields:
  repo, issue, issue_state, confirmation (unconfirmed|confirmed|stop-the-line),
  stop_the_line (none|open), pr_number, pr_state, pr_draft, pr_head_sha,
  ci (none|pending|fail|pass), verdict, verdict_sha, verdict_patch_id,
  verdict_matches_head (yes|no),
  body_marker_warning (none|confirmed-in-body),
  verdict_format_warning (none|malformed-verdict-comment),
  next_role (coordinator|human-confirm|owner|verifier|human-merge|done)

Marker conventions (first non-empty line of non-minimized comments):
  Issue comments:
    [READY-FOR-CONFIRM]  Coordinator finished drafting/revising; awaiting human confirmation
    [CONFIRMED]          Human confirmed the issue contract
    [STOP-THE-LINE]      Open blocker or plan correction; returns control to coordinator
  PR comments or reviews:
    [VERDICT: PASS] | [VERDICT: PASS+NOTES] | [VERDICT: FAIL]
    accompanied by metadata lines:
      - head_sha: `<sha>`
      - patch_id: `<patch-id>`

Options:
  --repo <owner/name>  Repository of the issue (default: resolved by gh in current repo)
  --pr <number>        Explicit pull request number instead of matching head issue-<N>
  --template           Print the contract issue template verbatim and exit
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
  [[ -z "$issue" && -z "$repo" && -z "$opt_pr" ]] ||
    die "--template cannot be combined with other arguments"
  [[ -f "$template_file" ]] || die "missing template: $template_file"
  cat "$template_file"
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

  def has_malformed_verdict:
    (first_line) as $fl
    | if ($fl | test("^\\[VERDICT:\\s*(PASS\\+NOTES|PASS|FAIL)\\](?:\\s|$)")) then
        false
      else
        (lines | map(gsub("^\\s+|\\s+$"; ""))) as $ls
        | (($ls | any(test("\\[VERDICT:\\s*(PASS\\+NOTES|PASS|FAIL)\\]")))
           or ($fl | test("^#+.*`?(PASS\\+NOTES|PASS|FAIL)`?.*(HEAD|head_sha|[0-9a-fA-F]{7,40})"; "i")))
      end;

  ($issue.state // "OPEN") as $issue_state
  | (($issue.body // "") | gsub("\r"; "") | test("(?m)^##\\s+(Task|任务)(:|：|\\s|$)")) as $body_has_task
  | (($issue.body // "") | gsub("\r"; "") | test("(?m)^[^>`]*\\[CONFIRMED\\](?:\\s|$)")) as $body_has_confirmed
  | (($issue.comments // [])
      | map(select((.isMinimized // false) | not))
      | sort_by(.createdAt // "")
      | map(
          (.body | first_line) as $line
          | if ($line | test("^\\[CONFIRMED\\](?:\\s|$)")) then "confirmed"
            elif ($line | test("^\\[STOP-THE-LINE\\](?:\\s|$)")) then "stop-the-line"
            elif ($line | test("^\\[READY-FOR-CONFIRM\\](?:\\s|$)")) then "ready-for-confirm"
            else empty
            end
        )) as $issue_markers
  | ($issue_markers[-1] // "") as $last_marker
  | (if $last_marker == "confirmed" then "confirmed"
     elif $last_marker == "stop-the-line" then "stop-the-line"
     else "unconfirmed"
     end) as $confirmation
  | (if $last_marker == "stop-the-line" then "open" else "none" end) as $stop_the_line
  | ($last_marker == "ready-for-confirm" or $body_has_task) as $issue_ready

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
  | (if $pr == null then []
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
     end) as $pr_entries
  | ($pr_entries | map(.body | extract_verdict) | (.[-1] // null)) as $last_verdict
  | (if ($confirmation == "unconfirmed" and $body_has_confirmed) then "confirmed-in-body" else "none" end) as $body_marker_warning
  | (if $last_verdict == null then "none" else $last_verdict.verdict end) as $verdict
  | (if $last_verdict == null then "none" else $last_verdict.sha end) as $verdict_sha
  | (if $last_verdict == null then "none" else $last_verdict.patch_id end) as $verdict_patch_id
  | (if ($verdict != "none" and $verdict_sha != "none" and $pr_head_sha != "none"
         and (($pr_head_sha | ascii_downcase) | startswith($verdict_sha)))
     then "yes" else "no" end) as $verdict_matches_head

  | (if ($issue_state == "CLOSED" or $pr_state == "MERGED") then "done"
     elif $confirmation == "stop-the-line" then "coordinator"
     elif $confirmation == "unconfirmed" then
       if $issue_ready then "human-confirm" else "coordinator" end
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
      "confirmation=\($confirmation)",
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
      "body_marker_warning=\($body_marker_warning)",
      "verdict_format_warning=\(if ($verdict == "none" and ($pr_entries | any(.body | has_malformed_verdict))) then "malformed-verdict-comment" else "none" end)",
      "next_role=\($next_role)"
    ] | join("\n")
'
