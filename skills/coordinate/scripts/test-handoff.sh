#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
handoff="${script_dir}/handoff.py"
worker_md="$(cd "${script_dir}/.." && pwd)/references/worker.md"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

export HOME="$tmp/home"
python3 - "$script_dir/../../../manifests/skills.json" <<'PY'
import json, sys
from pathlib import Path
for entry in json.loads(Path(sys.argv[1]).read_text())['skills']:
    if entry['source'] != 'personal' and entry.get('scope') == 'global':
        name = entry['name']
        target = Path.home() / '.agents/skills' / name
        target.mkdir(parents=True)
        (target / 'SKILL.md').write_text(f'Instructions for {name}.\n')
PY

fail() { printf '[FAIL] %s\n' "$*" >&2; exit 1; }

sha1="0123456789abcdef0123456789abcdef01234567"
sha2="fedcba9876543210fedcba9876543210fedcba98"
sha3="aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"

out_plan_disp="$tmp/plan-dispatch.md"
plan_meta="$(python3 "$handoff" dispatch \
  --playbook issue-delivery \
  --role plan-issue \
  --target "example/repo" \
  --base main \
  --goal "Fix stale cache after reconnect" \
  --constraints "Preserve public API; no schema changes" \
  --evidence "/tmp/repro.log" \
  --out "$out_plan_disp")"
grep -qxF -- "- Role: plan-issue" "$out_plan_disp" || fail "missing plan-issue role"
grep -qxF -- "- Base / Worktree: main | read-only (no implementation worktree yet)" "$out_plan_disp" || fail "missing default plan worktree"
grep -qxF -- "- Goal: Fix stale cache after reconnect" "$out_plan_disp" || fail "missing Goal"
grep -qxF -- "- Constraints: Preserve public API; no schema changes" "$out_plan_disp" || fail "missing Constraints / Auth"
grep -qxF -- "- Evidence: /tmp/repro.log" "$out_plan_disp" || fail "missing Primary Evidence"
grep -qxF "subject=[dispatch] issue-delivery/plan-issue example/repo" <<<"$plan_meta" || fail "bad plan dispatch subject: $plan_meta"

if python3 "$handoff" dispatch --playbook issue-delivery --role plan-issue --target "example/repo" --base main 2>/dev/null; then
  fail "plan-issue dispatch without --goal must fail"
fi

ship_disp="$(python3 "$handoff" dispatch \
  --playbook issue-delivery \
  --role ship-issue \
  --target "example/repo#42" \
  --base main \
  --worktree /tmp/wt-42 \
  --deltas "Keep default timeout unchanged")"
grep -qxF -- "- Scope Deltas: Keep default timeout unchanged" <<<"$ship_disp" || fail "missing Scope Deltas"

if python3 "$handoff" dispatch --playbook issue-delivery --role ship-issue --target "example/repo" --base main --worktree /tmp/wt 2>/dev/null; then
  fail "ship-issue dispatch without #<issue> must fail"
fi
if python3 "$handoff" dispatch --playbook issue-delivery --role verify-pr --target "example/repo" --base main --worktree /tmp/wt 2>/dev/null; then
  fail "verify-pr dispatch without #<issue> must fail"
fi
if python3 "$handoff" dispatch --playbook issue-delivery --role ship-issue --target "example/repo (PR #116)" --base main --worktree /tmp/wt 2>/dev/null; then
  fail "ship-issue dispatch with PR-only target must fail"
fi
if python3 "$handoff" dispatch --playbook issue-delivery --role verify-pr --target "example/repo (PR #116)" --base main --worktree /tmp/wt 2>/dev/null; then
  fail "verify-pr dispatch with PR-only target must fail"
fi

out_disp="$tmp/dispatch.md"
meta="$(python3 "$handoff" dispatch \
  --playbook issue-delivery \
  --role verify-pr \
  --target "AtticusZeller/skills#103 (PR #104)" \
  --base main \
  --worktree /tmp/wt \
  --run "Test invalid SHA rejection and --send failure preservation" \
  --audit "$sha1 -> /tmp/run.log" \
  --out "$out_disp")"
grep -qxF "  - Run Clues: Test invalid SHA rejection and --send failure preservation" "$out_disp" || fail "missing Run Clues"
grep -qxF "  - Audit: $sha1 -> /tmp/run.log" "$out_disp" || fail "missing Audit scope"
grep -qxF "subject=[dispatch] issue-delivery/verify-pr AtticusZeller/skills#103 (PR #104)" <<<"$meta" || fail "bad dispatch subject: $meta"

verify_no_run="$(python3 "$handoff" dispatch \
  --playbook issue-delivery \
  --role verify-pr \
  --target "example/repo#42 (PR #43)" \
  --base main \
  --worktree /tmp/wt)"
grep -qxF "  - Run Clues: Verifier decides independently after auditing the issue, diff, and Owner artifacts." <<<"$verify_no_run" || fail "missing default independent Run Clues"

if python3 "$handoff" dispatch --playbook issue-delivery --role scout --target "a/b#1" --base main --worktree /tmp/wt 2>/dev/null; then
  fail "invalid role for issue-delivery must fail"
fi

rfc_args=(--target 'example/repo#42 (PR #43)' --base main --worktree /tmp/feat-verify-pr)
rfc_disp=$(python3 "$handoff" dispatch --playbook design-first --role rfc-reviewer "${rfc_args[@]}")
grep -qxF -- '- Playbook: design-first' <<<"$rfc_disp" || fail 'wrong design playbook'
grep -qxF -- '- Role: rfc-reviewer' <<<"$rfc_disp" || fail 'wrong design role'
grep -qF 'playbooks/design-first.md' <<<"$rfc_disp" || fail 'missing RFC review instructions'
if grep -Eq '^[[:space:]]*- (Run Clues|Audit):' <<<"$rfc_disp"; then
  fail 'implementation audit leaked into RFC review'
fi
if python3 "$handoff" dispatch --playbook design-first --role verify-pr "${rfc_args[@]}" 2>/dev/null; then
  fail 'design-first must reject implementation reviewers'
fi

ref_disp="$(python3 "$handoff" dispatch \
  --playbook refactoring \
  --role owner \
  --target "a/b#2" \
  --base main \
  --worktree /tmp/wt \
  --contract "Preserve CLI exit codes")"
grep -qxF -- "- Pinned Contract & Target Shape: Preserve CLI exit codes" <<<"$ref_disp" || fail "missing refactoring contract"

if python3 "$handoff" dispatch --playbook issue-delivery --role plan --target "example/repo" --base main --goal "Alias role" 2>/dev/null; then
  fail "plan role alias must be rejected"
fi

plan_rec_json="$(python3 "$handoff" plan-receipt \
  --recommendation OPEN-ISSUE \
  --facts "Reproduced cache leak on reconnect in 2/2 runs" \
  --unknowns "None." \
  --options "1) Reset map on reconnect (simple, chosen) | 2) Rewrite session store" \
  --acceptance "Reconnect clears stale keys; unit test fails before fix and passes after" \
  --decisions "Confirm option 1 vs 2" \
  --draft "## Goal\n- Bug: stale cache" \
  --json)"
python3 - "$plan_rec_json" <<'PY'
import json, sys
d = json.loads(sys.argv[1])
assert d["type"] == "worker_done"
assert d["outcome"] == "succeeded"
assert d["subject"] == "[plan:OPEN-ISSUE]"
assert "- Recommendation: OPEN-ISSUE" in d["body"]
assert "- Acceptance Criteria: Reconnect clears stale keys" in d["body"]
PY

no_issue_rec="$(python3 "$handoff" plan-receipt \
  --recommendation NO-ISSUE \
  --facts "Observed behavior matches documented contract" \
  --unknowns "None." \
  --options "No code change needed" \
  --decisions "Confirm closing without filing an issue")"
grep -qxF -- "- Recommendation: NO-ISSUE" <<<"$no_issue_rec" || fail "missing NO-ISSUE recommendation"
grep -qxF -- "- Issue Draft: N/A" <<<"$no_issue_rec" || fail "missing N/A draft for NO-ISSUE"

if python3 "$handoff" plan-receipt --recommendation OPEN-ISSUE --facts f --unknowns u --options o --decisions d --acceptance a 2>/dev/null; then
  fail "OPEN-ISSUE plan-receipt without --draft must fail"
fi
if python3 "$handoff" plan-receipt --recommendation OPEN-ISSUE --facts f --unknowns u --options o --decisions d --draft dr 2>/dev/null; then
  fail "OPEN-ISSUE plan-receipt without --acceptance must fail"
fi

printf 'Line A\nLine B\n' > "$tmp/summary.txt"
deliv_json="$(python3 "$handoff" delivery-receipt \
  --playbook issue-delivery \
  --status READY-FOR-PR \
  --branch issue-103 \
  --head-sha "$sha1" \
  --summary "@$tmp/summary.txt" \
  --checks "Repo checks: PASS" \
  --runtime-evidence "$sha1 | smoke | /tmp/smoke.log" \
  --risks "None." \
  --json)"
python3 - "$deliv_json" "$sha1" <<'PY'
import json, sys
d = json.loads(sys.argv[1])
assert d["type"] == "worker_done"
assert d["outcome"] == "succeeded"
assert f"(`{sys.argv[2]}`)" in d["body"]
assert "  Line A\n  Line B" in d["body"]
PY

if python3 "$handoff" delivery-receipt --playbook issue-delivery --status READY-FOR-PR --branch issue-1 --head-sha deadbeef --summary s --checks c --runtime-evidence None --risks None 2>/dev/null; then
  fail "short SHA must fail"
fi

ref_deliv="$(python3 "$handoff" delivery-receipt \
  --playbook refactoring \
  --status BLOCKED \
  --branch refactor-x \
  --head-sha "$sha1" \
  --structure "Split parser" \
  --pin "Golden fixture test" \
  --legacy-deleted "Removed parseLegacy" \
  --equivalence "Byte-identical diff" \
  --reader-load "3 layers -> 1" \
  --checks "Repo checks: PASS" \
  --reverted "None." \
  --risks "Blocked on upstream")"
grep -qxF -- "- Reader-Load Delta: 3 layers -> 1" <<<"$ref_deliv" || fail "missing refactoring delivery field"

ver_out="$(python3 "$handoff" verification-receipt \
  --playbook issue-delivery \
  --verdict PASS \
  --head-sha "$sha1" \
  --patch-id "$sha2" \
  --rebase-of "$sha3" \
  --gates "CI green" \
  --execution rebase-carry-forward \
  --criteria-status all-met \
  --layered-audit "Clean" \
  --runs "Carry-forward" \
  --owner-artifacts "None." \
  --visuals "N/A — CLI only" \
  --gaps "None." \
  --findings "None." \
  --decision "Ready to merge")"
grep -qxF -- "- Head SHA / Patch ID: \`$sha1\` | \`$sha2\` (rebase_of: \`$sha3\`)" <<<"$ver_out" || fail "missing rebase_of"
grep -qxF -- "- Acceptance Criteria: all-met" <<<"$ver_out" || fail "missing Acceptance Criteria line"

ver_fail_unmet="$(python3 "$handoff" verification-receipt \
  --playbook issue-delivery \
  --verdict FAIL \
  --head-sha "$sha1" \
  --patch-id "$sha2" \
  --gates "CI green" \
  --execution independent \
  --criteria-status unmet-needs-human \
  --layered-audit "Explicit criterion 2 unmet" \
  --runs "Ran independent check" \
  --owner-artifacts "None." \
  --visuals "N/A — CLI only" \
  --gaps "None." \
  --findings "Blocking: explicit acceptance criterion 2 unmet" \
  --decision "Revise issue contract or fix before merge")"
grep -qxF -- "- Acceptance Criteria: unmet-needs-human" <<<"$ver_fail_unmet" || fail "missing unmet-needs-human field"

if python3 "$handoff" verification-receipt --playbook issue-delivery --verdict PASS+NOTES --head-sha "$sha1" --patch-id "$sha2" --gates "CI green" --execution independent --criteria-status unmet-needs-human --layered-audit a --runs r --owner-artifacts o --visuals v --gaps g --findings f --decision d 2>/dev/null; then
  fail "PASS+NOTES with unmet-needs-human must fail"
fi
if python3 "$handoff" verification-receipt --playbook issue-delivery --verdict PASS --head-sha "$sha1" --patch-id "$sha2" --gates "CI green" --execution independent --criteria-status unmet-fix --layered-audit a --runs r --owner-artifacts o --visuals v --gaps g --findings f --decision d 2>/dev/null; then
  fail "PASS with unmet-fix must fail"
fi
if python3 "$handoff" verification-receipt --playbook issue-delivery --verdict PASS --head-sha "$sha1" --patch-id "$sha2" --gates "CI green" --execution independent --layered-audit a --runs r --owner-artifacts o --visuals v --gaps g --findings f --decision d 2>/dev/null; then
  fail "issue-delivery verification-receipt without --criteria-status must fail"
fi
if python3 "$handoff" verification-receipt --playbook issue-delivery --verdict PASS --head-sha "$sha1" --patch-id "$sha2" --gates "CI green" --execution "blocked (no GPU)" --criteria-status all-met --layered-audit a --runs r --owner-artifacts o --visuals v --gaps g --findings f --decision d 2>/dev/null; then
  fail "PASS with blocked execution must fail"
fi
if python3 "$handoff" verification-receipt --playbook issue-delivery --verdict PASS --head-sha "$sha1" --patch-id "$sha2" --gates "CI green" --execution rebase-carry-forward --criteria-status all-met --layered-audit a --runs r --owner-artifacts o --visuals v --gaps g --findings f --decision d 2>/dev/null; then
  fail "rebase-carry-forward without --rebase-of must fail"
fi

ref_ver="$(python3 "$handoff" verification-receipt \
  --playbook refactoring \
  --verdict PASS \
  --head-sha "$sha1" \
  --patch-id "$sha2" \
  --gates "CI green" \
  --execution independent \
  --pin-audit "Pinned" \
  --legacy-audit "Deleted" \
  --reader-load-verdict "Improved" \
  --visuals "N/A — pure refactor" \
  --gaps "None." \
  --findings "None." \
  --decision "Ready to merge")"
grep -qxF -- "- Pin & Equivalence Audit: Pinned" <<<"$ref_ver" || fail "refactoring verification-receipt regressed"

stop_out="$(python3 "$handoff" stop-the-line --blocked "GPU smoke" --evidence "CUDA OOM" --options "1) smaller batch | 2) stub" --need "Pick option")"
grep -qxF "[STOP-THE-LINE]" <<<"$stop_out" || fail "missing STOP-THE-LINE header"

cat >"$tmp/orca-stub" <<'EOF'
#!/usr/bin/env bash
if [[ $1 == agent ]]; then
  case "$2" in
    installed) printf '%s\n' '{"ok":true,"result":{"agents":[{"id":"antigravity","default":true},{"id":"pi"}]}}' ;;
    models) printf '%s\n' '{"ok":true,"result":{"models":[{"id":"m1","isDefault":true,"efforts":[{"value":"low"},{"value":"high"}]},{"id":"m2","efforts":[]}]}}' ;;
    *) exit 2 ;;
  esac
  exit 0
fi
printf '%s\n' "$@" >"$ORCA_ARGS_LOG"
printf '%s\n' "$2" >>"$ORCA_ARGS_LOG.calls"
body_file=""
while (($#)); do
  if [[ "$1" == "--body-file" || "$1" == "--spec-file" ]]; then body_file="$2"; shift 2; continue; fi
  shift
done
[[ -f "$body_file" ]] && cp "$body_file" "$ORCA_BODY_COPY"
printf '%s' "${ORCA_REPLY:-}"
exit "${ORCA_EXIT_CODE:-0}"
EOF
chmod +x "$tmp/orca-stub"

dry_cmd="$(ORCA_CLI_COMMAND="$tmp/orca-stub" python3 "$handoff" stop-the-line \
  --blocked "step 2" --evidence "boom" --options "1) fix" --need "confirm" \
  --send --dry-run --to dispatch:d1 --interrupt -- --priority urgent)"
[[ ! -e "$tmp/orca-args.log" ]] || fail "dry-run executed stub"
grep -qF -- "--type escalation" <<<"$dry_cmd" || fail "missing escalation type in dry-run"
grep -qF -- "--priority urgent" <<<"$dry_cmd" || fail "missing passthrough flag in dry-run"

ORCA_CLI_COMMAND="$tmp/orca-stub" ORCA_ARGS_LOG="$tmp/orca-args.log" ORCA_BODY_COPY="$tmp/orca-body.md" \
  python3 "$handoff" stop-the-line \
  --blocked "step 2" --evidence "boom" --options "1) fix" --need "confirm" \
  --send --to dispatch:d1 --task-id t1 --dispatch-id d1 --out "$tmp/sent.md" -- --priority high
grep -qxF "orchestration" "$tmp/orca-args.log" || fail "missing orchestration subcommand"
grep -qxF "send" "$tmp/orca-args.log" || fail "missing send verb"
grep -qxF "escalation" "$tmp/orca-args.log" || fail "missing escalation type"
! grep -qxF -- "--outcome" "$tmp/orca-args.log" || fail "escalation must not pass --outcome"
grep -qxF "dispatch:d1" "$tmp/orca-args.log" || fail "missing recipient"
grep -qxF "high" "$tmp/orca-args.log" || fail "missing passthrough priority"
cmp "$tmp/sent.md" "$tmp/orca-body.md" || fail "sent body file mismatch"

if ORCA_CLI_COMMAND="$tmp/orca-stub" ORCA_EXIT_CODE=7 ORCA_ARGS_LOG="$tmp/fail-args.log" ORCA_BODY_COPY="$tmp/fail-body.md" \
  python3 "$handoff" stop-the-line \
  --blocked "step 2" --evidence "boom" --options "1) fix" --need "confirm" \
  --send --out "$tmp/failed.md" 2>"$tmp/fail.err"; then
  fail "non-zero Orca exit must propagate"
fi
[[ -f "$tmp/failed.md" ]] || fail "body file must be preserved on Orca send failure"
grep -qF "$tmp/failed.md" "$tmp/fail.err" || fail "stderr must print preserved body file path"

plan_start_dry="$(ORCA_CLI_COMMAND="$tmp/orca-stub" python3 "$handoff" dispatch \
  --playbook issue-delivery --role plan-issue --target "example/repo" --base main --goal "Investigate bug" \
  --start --dry-run -- --environment local --agent antigravity)"
grep -qF "orchestration worker-start --spec-file '<temp-spec-file>' --environment local --worktree current --agent antigravity --model m1 --effort high" <<<"$plan_start_dry" || fail "plan-issue --start must respect runtime defaults: $plan_start_dry"

plan_start_dedup="$(ORCA_CLI_COMMAND="$tmp/orca-stub" python3 "$handoff" dispatch \
  --playbook issue-delivery --role plan-issue --target "example/repo" --base main --goal "Investigate bug" \
  --start --dry-run -- --keep-open --environment local)"
keep_open_count="$(grep -o -- '--keep-open' <<<"$plan_start_dedup" | wc -l | tr -d ' ')"
[[ "$keep_open_count" == "1" ]] || fail "expected explicit --keep-open exactly once: $plan_start_dedup"

start_dry="$(ORCA_CLI_COMMAND="$tmp/orca-stub" python3 "$handoff" dispatch \
  --playbook issue-delivery --role ship-issue --target "a/b#1" --base main --worktree current \
  --start --dry-run -- --environment local --worktree current --agent antigravity)"
grep -qF "orchestration worker-start --spec-file '<temp-spec-file>' --environment local --worktree current --agent antigravity" <<<"$start_dry" || fail "bad --start dry-run: $start_dry"

ORCA_CLI_COMMAND="$tmp/orca-stub" ORCA_ARGS_LOG="$tmp/start-args.log" ORCA_BODY_COPY="$tmp/start-spec.md" \
  python3 "$handoff" dispatch \
  --playbook issue-delivery --role ship-issue --target "a/b#1" --base main --worktree current \
  --start --out "$tmp/spec-out.md" -- --environment local --worktree current --agent antigravity
grep -qxF "worker-start" "$tmp/start-args.log" || fail "missing worker-start verb"
grep -qxF -- "--spec-file" "$tmp/start-args.log" || fail "missing --spec-file"
grep -qxF "antigravity" "$tmp/start-args.log" || fail "missing passthrough agent"
cmp "$tmp/spec-out.md" "$tmp/start-spec.md" || fail "spec file mismatch"

if python3 "$handoff" dispatch --playbook issue-delivery --role ship-issue --target "a/b#1" --base main --worktree current --start --send 2>/dev/null; then
  fail "--start and --send together must fail"
fi

export ORCA_CLI_COMMAND="$tmp/orca-stub" ORCA_ARGS_LOG="$tmp/routes" ORCA_BODY_COPY="$tmp/mail"
plan_route=(dispatch --playbook issue-delivery --role plan-issue --target 'example/repo#42' --base main --out "$tmp/plan")
python3 "$handoff" "${plan_route[@]}" --start --goal 'Check quoting' --worktree /tmp/issue-42
grep -qxF -- '- Base / Worktree: main | /tmp/issue-42' "$tmp/mail" || fail 'lost initial plan checkout'
python3 "$handoff" "${plan_route[@]}" --send --to dispatch:plan42 --resume --evidence 'Recheck -n'
grep -qxF -- '- Base / Worktree: main | unchanged (read-only)' "$tmp/mail" || fail 'continuation reset the plan checkout'
python3 "$handoff" "${plan_route[@]}" --send --to dispatch:plan42 --resume --worktree /tmp/review-42
grep -qxF -- '- Base / Worktree: main | /tmp/review-42' "$tmp/mail" || fail 'ignored updated plan checkout'

evidence="$tmp/checks.txt"
printf '%s\n' "bash check.sh lint | $sha1 | default | PASS | /tmp/lint.log" 'cli: pending' >"$evidence"
dispatch_help="$(python3 "$handoff" dispatch --help)"
for pair in issue-delivery/{ship-issue,plan-issue,verify-pr} issue-free/verify-pr refactoring/{scout,owner,verifier} design-first/rfc-reviewer; do
  grep -qwF "${pair#*/}" <<<"$(grep -F "${pair%/*}: " <<<"$dispatch_help")" || fail "dispatch help missing $pair"
  args=(dispatch --playbook "${pair%/*}" --role "${pair#*/}" "${rfc_args[@]}" --evidence "@$evidence" --out "$tmp/brief")
  initial=(--start --overrides 'Remain offline')
  case "$pair" in
    issue-free/verify-pr)
      args=(dispatch --playbook issue-free --role verify-pr --target 'demo/app (PR #43)' --base main --worktree current --evidence "@$evidence" --out "$tmp/brief")
      initial+=(--goal 'Check quoting against the agreed CLI behavior') ;;
    issue-delivery/plan-issue) initial+=(--goal 'Check quoting' --constraints 'Read only') ;;
    refactoring/*) initial+=(--contract 'Preserve quoted flags') ;;
  esac
  for route in start resume; do
    transport=("${initial[@]}")
    if [[ $route == resume ]]; then transport=(--send --to dispatch:d42 --resume); fi
    python3 "$handoff" "${args[@]}" "${transport[@]}"
    grep -qxF -- '- Evidence:' "$tmp/mail" || fail "$pair $route lost evidence"
    grep -qxF "  bash check.sh lint | $sha1 | default | PASS | /tmp/lint.log" "$tmp/mail" || fail "$pair $route lost check identity"
    grep -qxF '  cli: pending' "$tmp/mail" || fail "$pair $route lost remaining work"
    if [[ $route == start ]]; then
      reply="$(sed -n 's/^- Reply: //p' "$tmp/mail")"
      if [[ $pair == issue-free/verify-pr ]]; then
        grep -qF -- 'Check quoting against the agreed CLI behavior' "$tmp/mail" || fail 'missing issue-free criteria'
        [[ $reply == *'verification-receipt --playbook issue-free '* ]] || fail 'missing issue-free PR receipt'
      fi
      grep -qxF 'worker-start' "$tmp/routes" || fail "$pair did not start"
    else
      if grep -Eq '^(### Source:|- Reply:)' "$tmp/mail"; then fail "$pair repeated kickoff on continuation"; fi
      grep -qxF send "$tmp/routes" || fail "$pair did not send"
      grep -qxF dispatch:d42 "$tmp/routes" || fail "$pair did not resume d42"
      grep -qF 'Continue' "$tmp/mail" || fail "$pair missing continuation"
      grep -qF "$worker_md" "$tmp/mail" || fail "$pair missing recovery instructions"
      if grep -Eq 'before anything else|None\.|^- (Goal|Constraints|Pinned Contract & Target Shape|Out of Scope / Overrides|Overrides|Scope Deltas):|^  - (Run Clues|Audit):' "$tmp/mail"; then
        fail "$pair repeated kickoff or reset omitted fields"
      fi
    fi
  done
  case "$pair" in
    refactoring/scout|design-first/rfc-reviewer) [[ -z $reply ]] || fail "$pair unexpected receipt"; continue ;;
  esac
  python3 - "$reply" "$sha1" "$sha2" <<'PY'
import shlex, subprocess, sys
cmd = shlex.split(sys.argv[1])
assert cmd and "--send" not in cmd
for i in range(2, len(cmd)):
    if cmd[i] == "40-hex":
        cmd[i] = sys.argv[2 if cmd[i-1] == "--head-sha" else 3]
    elif "|" in cmd[i]:
        cmd[i] = "NO-ISSUE" if cmd[i-1] == "--recommendation" else cmd[i].split("|")[0]
    elif cmd[i] == "…":
        cmd[i] = "test input"
subprocess.run(cmd, check=True, stdout=subprocess.DEVNULL)
PY
done
if python3 "$handoff" dispatch --playbook refactoring --role owner "${rfc_args[@]}" --start --dry-run 2>/dev/null; then
  fail 'new refactoring worker requires a pinned contract'
fi
followup=(dispatch --playbook issue-delivery --role verify-pr "${rfc_args[@]}" --send --to dispatch:d42 --resume)
: >"$tmp/routes.calls"
if ORCA_EXIT_CODE=7 python3 "$handoff" "${followup[@]}" --run 'Recheck quoting' --audit "$sha1 -> /tmp/run.log" --out "$tmp/recheck" 2>"$tmp/resume.err"; then
  fail 'failed continuation must surface to the Coordinator'
else
  [[ $? == 7 && $(cat "$tmp/routes.calls") == send ]] || fail 'failed continuation retried or changed status'
  cmp "$tmp/recheck" "$tmp/mail" || fail 'failed continuation lost message'
  grep -qxF '  - Run Clues: Recheck quoting' "$tmp/mail" || fail 'lost updated run scope'
  grep -qxF "  - Audit: $sha1 -> /tmp/run.log" "$tmp/mail" || fail 'lost updated audit scope'
fi


valid_count=0
invalid_count=0
for pair in issue-delivery/{plan-issue,ship-issue,verify-pr} refactoring/{scout,owner,verifier} design-first/rfc-reviewer; do
  pb="${pair%/*}"
  rl="${pair#*/}"
  base_cmd=(python3 "$handoff" dispatch --playbook "$pb" --role "$rl" --target "example/repo#42" --base main --worktree current)
  for opt in goal constraints deltas run audit contract; do
    marker="marker-${rl}-${opt}"
    expected_ok=0
    case "$pair:$opt" in
      issue-delivery/plan-issue:goal|issue-delivery/plan-issue:constraints|issue-delivery/ship-issue:deltas|issue-delivery/verify-pr:run|issue-delivery/verify-pr:audit|refactoring/*:contract)
        expected_ok=1 ;;
    esac
    extra=()
    if [[ "$pair" == "issue-delivery/plan-issue" && "$opt" != "goal" ]]; then
      extra+=(--goal "base-goal")
    elif [[ "$pb" == "refactoring" && "$opt" != "contract" ]]; then
      extra+=(--contract "base-contract")
    fi
    if [[ $expected_ok -eq 1 ]]; then
      out="$("${base_cmd[@]}" "${extra[@]}" "--${opt}" "$marker")" || fail "$pair --${opt} must succeed"
      grep -qF "$marker" <<<"$out" || fail "$pair --${opt} dropped value"
      valid_count=$((valid_count + 1))
    else
      rc=0
      "${base_cmd[@]}" "${extra[@]}" "--${opt}" "$marker" >"$tmp/mat.out" 2>"$tmp/mat.err" || rc=$?
      [[ $rc -eq 2 ]] || fail "$pair --${opt} must exit 2, got $rc"
      grep -qF -- "--${opt}" "$tmp/mat.err" || fail "$pair --${opt} stderr missing flag name"
      grep -qF -- "--overrides" "$tmp/mat.err" || fail "$pair --${opt} stderr missing --overrides"
      if [[ "$pair" == "issue-delivery/ship-issue" ]]; then
        grep -qF -- "--deltas" "$tmp/mat.err" || fail "$pair --${opt} stderr missing --deltas"
      fi
      invalid_count=$((invalid_count + 1))
    fi
  done
done
[[ $valid_count -eq 8 && $invalid_count -eq 34 ]] || fail "matrix counts mismatch: valid=$valid_count invalid=$invalid_count"

bad_ship=(python3 "$handoff" dispatch --playbook issue-delivery --role ship-issue --target "example/tools#12" --base main --worktree current)
rc=0
"${bad_ship[@]}" --goal "" --constraints "" 2>"$tmp/empty.err" || rc=$?
[[ $rc -eq 2 ]] || fail "empty incompatible flags must exit 2, got $rc"
for token in --goal --constraints --deltas --overrides; do
  grep -qF -- "$token" "$tmp/empty.err" || fail "empty incompatible stderr missing $token"
done

printf 'keep-me\n' >"$tmp/existing.md"
for mode in render existing start send; do
  case "$mode" in
    render) extra=(--out "$tmp/no-write.md") ;;
    existing) extra=(--out "$tmp/existing.md") ;;
    start) extra=(--start --out "$tmp/no-start.md") ;;
    send) extra=(--send --to dispatch:d42 --out "$tmp/no-send.md") ;;
  esac
  rc=0
  ORCA_ARGS_LOG="$tmp/bad-routes" ORCA_BODY_COPY="$tmp/bad-mail" "${bad_ship[@]}" --goal demo "${extra[@]}" 2>/dev/null || rc=$?
  [[ $rc -eq 2 ]] || fail "incompatible $mode must exit 2, got $rc"
done
[[ ! -e "$tmp/no-write.md" && ! -e "$tmp/no-start.md" && ! -e "$tmp/no-send.md" ]] || fail "incompatible dispatch created --out"
[[ "$(cat "$tmp/existing.md")" == "keep-me" ]] || fail "incompatible dispatch overwrote existing --out"
[[ ! -e "$tmp/bad-routes" && ! -e "$tmp/bad-routes.calls" && ! -e "$tmp/bad-mail" ]] || fail "incompatible dispatch invoked Orca stub"

resume=(dispatch --playbook issue-delivery --role plan-issue --target demo/app --base main --evidence 'waiting on J42')
python3 "$handoff" "${resume[@]}" --resume >"$tmp/preview"
python3 "$handoff" "${resume[@]}" --send --to dispatch:abc --resume
cmp "$tmp/preview" "$tmp/mail" || fail 'offline resume differs from the delivered brief'

plan=(plan-receipt --recommendation OPEN-ISSUE --facts repro --unknowns none --options fix --decisions none)
draft=$'## Goal\nFix quoting\n\n## Verification\n- Preserve --foo as data\n\n## Task\n- Update parser'
body=$(python3 "$handoff" "${plan[@]}" --draft "$draft")
[[ $(grep -c 'Preserve --foo' <<<"$body") == 1 && $body == *'Acceptance Criteria: See Issue Draft'* ]] || fail 'duplicated or missing acceptance'
if python3 "$handoff" "${plan[@]}" --draft $'## Verification\n\n## Task\n- foo' 2>/dev/null; then fail 'empty verification section accepted'; fi

fix=(delivery-receipt --playbook issue-delivery --branch issue-42 --status READY-FOR-REVERIFY --head-sha "$sha1" --checks 'CLI pass /logs/new' --risks none --summary 'fix quoting')
if python3 "$handoff" "${fix[@]}" 2>/dev/null; then fail 'missing runtime evidence on full receipt'; fi
body=$(python3 "$handoff" "${fix[@]}" --since "$sha2")
[[ $body == *"$sha1"* && $body == *"$sha2"* && $body == *'/logs/new'* && $body != *'Runtime Evidence:'* ]] || fail 'incomplete delta or reset evidence'
review=(verification-receipt --playbook issue-delivery --since "$sha2" --head-sha "$sha1" --patch-id "$sha3" --gates 'CLI fail /logs/J42' --execution independent --criteria-status unmet-fix --runs 'CLI exit 1' --gaps none --findings 'Blocking: exit 1' --decision fix)
body=$(python3 "$handoff" "${review[@]}" --verdict FAIL --json)
jq -e --arg old "$sha2" --arg new "$sha1" '.outcome=="failed" and (.body|contains($old) and contains($new) and contains("/logs/J42") and contains("Blocking:"))' <<<"$body" >/dev/null
if python3 "$handoff" "${review[@]}" --verdict PASS 2>/dev/null; then fail 'delta passed with unmet criteria'; fi
if python3 "$handoff" "${fix[@]}" --since bad 2>/dev/null; then fail 'invalid receipt base'; fi

: >"$tmp/routes.calls"
for mode in send follow refused interrupted corrupt; do
  rc=0
  case "$mode" in
    send) reply='{"ok":true,"result":{"messageId":"m1"}}'; status=0; expected=accepted ;;
    follow) reply='{"ok":true,"result":{"delivery":"reopened","dispatchId":"d43","followUpOf":"d42","runId":"r1","taskId":"t2"}}'; status=0; expected=accepted ;;
    refused) reply='{"ok":false,"error":{"code":"dispatch_inactive","data":{"orchestrationRequestId":"req1"}}}'; status=7; expected=failed ;;
    interrupted) reply=''; status=124; expected=unknown ;;
    corrupt) reply='{"ok":true,"result":{}}'; status=0; expected=unknown ;;
  esac
  ORCA_REPLY="$reply" ORCA_EXIT_CODE="$status" python3 "$handoff" "${followup[@]}" --json --out "$tmp/msg" >"$tmp/result" 2>"$tmp/log" || rc=$?
  grep -qxF -- --json "$tmp/routes" || fail 'did not request JSON from Orca'
  cmp "$tmp/mail" "$tmp/msg" || fail 'transport lost body'
  jq -e --arg state "$expected" --arg file "$tmp/msg" --argjson code "$status" '.delivery==$state and .exit_code==$code and .body_file==$file and (has("body")|not)' "$tmp/result" >/dev/null
  if [[ $mode == corrupt ]]; then [[ $rc != 0 ]] || fail 'accepted malformed receipt'; else [[ $rc == "$status" ]] || fail 'lost exit code'; fi
  case "$mode" in
    send) jq -e '.message_id=="m1"' "$tmp/result" >/dev/null ;;
    follow) jq -e '.continuation=="reopened" and .dispatch_id=="d43" and .run_id=="r1" and .task_id=="t2"' "$tmp/result" >/dev/null ;;
    refused) jq -e '.error=="dispatch_inactive" and .request_id=="req1"' "$tmp/result" >/dev/null ;;
  esac
done
[[ $(wc -l <"$tmp/routes.calls") == 5 ]] || fail 'transport retried'

: >"$tmp/routes.calls"
rc=0
ORCA_CLI_COMMAND="$tmp/no-executable" python3 "$handoff" "${followup[@]}" --json --out "$tmp/unsent" >"$tmp/result" 2>"$tmp/log" || rc=$?
[[ $rc == 127 && ! -s $tmp/routes.calls && -s $tmp/unsent ]] || fail 'missing executable lost unsent body'
jq -e '.delivery=="failed" and .exit_code==127' "$tmp/result" >/dev/null
ORCA_REPLY='{"ok":true,"result":{"dispatchId":"initial","runId":"r1","taskId":"t1"}}' python3 "$handoff" "${resume[@]}" --goal fix --start --json -- --json >"$tmp/result"
jq -e '.delivery=="accepted" and .dispatch_id=="initial"' "$tmp/result" >/dev/null
[[ $(grep -cxF -- --json "$tmp/routes") == 1 ]] || fail 'duplicated transport flag'
for bad in wrong-run wrong-target; do
  reply='{"ok":true,"result":{"delivery":"follow_up","dispatchId":"d43","followUpOf":"d42","runId":"r1"}}'
  if [[ $bad == wrong-run ]]; then reply=${reply/r1/r2}; else reply=${reply/d42/d41}; fi
  if ORCA_REPLY="$reply" python3 "$handoff" "${followup[@]}" --run-id r1 --json >"$tmp/result"; then fail 'mismatched continuation'; fi
  jq -e '.delivery=="unknown" and (has("dispatch_id")|not)' "$tmp/result" >/dev/null
done
[[ $(wc -l <"$tmp/routes.calls") == 3 ]] || fail 'unexpected repeat delivery'

ref_review=(verification-receipt --playbook refactoring --since "$sha2" --verdict PASS --head-sha "$sha1" --patch-id "$sha3" --gates PASS --execution independent --reader-load-verdict IMPROVED --gaps none --findings none --decision merge)
if python3 "$handoff" "${ref_review[@]}" 2>/dev/null; then fail 'delta dropped mandatory independent check'; fi
python3 "$handoff" "${ref_review[@]}" --pin-audit 'diff /old /new exit 0' >"$tmp/ref-delta"
grep -qF 'diff /old /new exit 0' "$tmp/ref-delta" || fail 'lost independent audit'

linked=(delivery-receipt --playbook issue-delivery --branch release --head-sha "$sha1" --status BLOCKED
  --summary 'J42 blocked' --checks 'J42 fail exit=1 out/J42.log' --runtime-in-checks --risks 'do not release')
for prior in '' "$sha2"; do
  reply="$(python3 "$handoff" "${linked[@]}" ${prior:+--since "$prior"} --json)"
  jq -e --arg prior "$prior" '.outcome == "failed" and (.body |
    (if $prior == "" then (contains("Changes since:") | not) else contains("Changes since: " + $prior) end) and
    contains("Runtime Evidence: See Checks Run") and
    contains("J42 fail exit=1 out/J42.log") and (split("out/J42.log") | length == 2))' <<<"$reply" >/dev/null || fail 'lost linked failure'
done
if python3 "$handoff" "${linked[@]}" --since bad --out "$tmp/conflict" 2>/dev/null; then fail 'linked evidence skipped SHA validation'; fi
if python3 "$handoff" "${linked[@]}" --runtime-evidence none --out "$tmp/conflict" 2>/dev/null; then fail 'two evidence sources'; fi
if python3 "$handoff" delivery-receipt --playbook refactoring --branch release --status BLOCKED --head-sha "$sha1" \
    --structure changed --pin snapshot --legacy-deleted none --equivalence failed --reader-load lower --reverted none \
    --checks J42 --risks blocked --runtime-in-checks --out "$tmp/conflict" 2>/dev/null; then fail 'issue-only link on refactor'; fi
[[ ! -e $tmp/conflict ]] || fail 'invalid link wrote output'

: >"$tmp/routes.calls"
for mode in start send; do
  args=("${followup[@]}")
  if [[ $mode == start ]]; then args=("${resume[@]}" --goal fix --start); fi
  rc=0
  python3 "$handoff" "${args[@]}" --json --out "$tmp/full.md" -- --full 2>"$tmp/full.err" || rc=$?
  [[ $rc == 2 && ! -e $tmp/full.md && ! -s $tmp/routes.calls ]] || fail "compact $mode with --full must fail before any side effects"
  grep -qF -- '-- --json --full' "$tmp/full.err" || fail "missing raw output guidance for $mode"
done
raw='{"ok":true,"result":{"message":{"id":"m-full"}}}'
ORCA_REPLY="$raw" python3 "$handoff" "${followup[@]}" -- --json --full >"$tmp/raw-full.out"
grep -qxF -- '--json' "$tmp/routes" || fail 'lost raw JSON flag'
grep -qxF -- '--full' "$tmp/routes" || fail 'lost raw output flags'
printf '%s' "$raw" | cmp - "$tmp/raw-full.out" || fail 'changed raw Orca output'

issue_free=(dispatch --playbook issue-free --target demo/app --base main --worktree current)
issue_free_args=("${issue_free[@]}" --goal 'Fix archive cleanup')
for role in owner verifier; do
  python3 "$handoff" "${issue_free_args[@]}" --role "$role" --start --effort low
  grep -qxF -- "- Playbook: issue-free" "$tmp/mail" || fail "wrong playbook for $role"
  grep -qxF -- "- Role: $role" "$tmp/mail" || fail "missing issue-free $role"
  if grep -q '^- Reply:' "$tmp/mail"; then fail 'issue-free role used an Issue receipt'; fi
  python3 - "$tmp/routes" <<'PY'
from pathlib import Path
import sys
args = Path(sys.argv[1]).read_text().splitlines()
assert args[4:] == ['--environment', 'local', '--worktree', 'current', '--agent', 'antigravity', '--model', 'm1', '--effort', 'low'], args
PY
  python3 "$handoff" "${issue_free[@]}" --role "$role" --send --to dispatch:d1 --resume --evidence 'Recheck archives with spaces'
  grep -qxF -- '- Evidence: Recheck archives with spaces' "$tmp/mail" || fail 'lost updated evidence'
  grep -qF -- 'playbooks/issue-free.md' "$tmp/mail" || fail 'missing issue-free recovery path'
  if grep -q '^### Source:' "$tmp/mail"; then fail 'continuation repeated role text'; fi
done
python3 "$handoff" "${issue_free_args[@]}" --role owner --start --agent pi --model m2 -- --task-title 'Keep title'
grep -qxF -- 'Keep title' "$tmp/routes" || fail 'dropped start arguments'
if grep -qxF -- --effort "$tmp/routes"; then fail 'effort invented for unsupported model'; fi
python3 "$handoff" "${issue_free_args[@]}" --role owner --start -- --agent pi --model m1 --effort low
grep -qxF -- low "$tmp/routes" || fail 'explicit native effort lost'
: >"$tmp/routes.calls"
reject_start() {
  local rc=0
  python3 "$handoff" "${issue_free_args[@]}" --role owner --out "$tmp/invalid-start" "$@" 2>"$tmp/error" || rc=$?
  [[ $rc == 2 && ! -e $tmp/invalid-start && ! -s $tmp/routes.calls ]] || fail "invalid launch reached output: $*"
}
reject_start --start --agent agy
reject_start --start --agent agy --agent pi
reject_start --start --model m2 --model m1
reject_start --start --effort unsupported --effort low
reject_start --start -- --agent agy --agent pi
reject_start --start -- --agent low
reject_start --start --model unknown
reject_start --start --model m2 --effort low
reject_start --start --effort unsupported
reject_start --start --agent pi -- --agent antigravity
reject_start --start -- --spec-file /other
reject_start --start --agent pi -- --terminal t1
reject_start --send --to dispatch:d1 --effort low
reject_start --resume --start
reject_start --resume --send
reject_start --resume --send --to run:r1
reject_start --resume --send --to dispatch:
reject_start --send --to dispatch:d1 --reply
reject_start --start --target 'demo/app#0'
reject_start --start --target 'demo/app#42'
reject_start --start --target 'https://github.com/demo/app/issues/42'
reject_start --start --target 'https://github.com/demo/app/pull/42'
pr_only=(dispatch --playbook issue-free --role verify-pr --base main --worktree current --goal 'Preserve CLI output')
python3 "$handoff" "${pr_only[@]}" --target https://github.com/demo/app/pull/43 >"$tmp/pr-brief"
for target in 'demo/app' 'demo/app#42' 'demo/app#42 (PR #43)' 'demo/app (PR #0)' 'https://github.com/demo/app/pull/0'; do
  if python3 "$handoff" "${pr_only[@]}" --target "$target" --start --out "$tmp/invalid-start" 2>/dev/null; then fail "invalid issue-free PR: $target"; fi
done
pr_receipt=(verification-receipt --playbook issue-free --verdict PASS --head-sha "$sha1" --patch-id "$sha2" --gates green --execution independent --layered-audit clean --runs smoke --owner-artifacts none --visuals none --gaps none --findings none --decision merge)
if python3 "$handoff" "${pr_receipt[@]}" 2>/dev/null; then fail 'missing acceptance criteria status'; fi
if python3 "$handoff" "${pr_receipt[@]}" --criteria-status unmet-fix 2>/dev/null; then fail 'issue-free PASS with unmet criteria'; fi
issue_review=(dispatch --playbook issue-delivery --role verify-pr --base main --worktree current)
python3 "$handoff" "${issue_review[@]}" --target 'https://github.com/demo/app/issues/42 (PR #43)' >"$tmp/url-brief"
for repo in team/merge-pr team/pr team/infra.pr; do
  for role in ship-issue verify-pr; do
    target="$repo#42"
    if [[ $role == verify-pr ]]; then target+=" (PR #87)"; fi
    python3 "$handoff" dispatch --playbook issue-delivery --role "$role" --base main --worktree current --target "$target" >"$tmp/issue-brief"
    grep -qxF -- "- Target: $target" "$tmp/issue-brief" || fail "lost Issue target: $target"
  done
done
for target in 'https://github.com/demo/app/pull/42' 'demo/app PR #42' 'demo/app PR#42' 'PR#42' 'https://github.com/demo/app/issues/0'; do
  if python3 "$handoff" "${issue_review[@]}" --target "$target" 2>/dev/null; then fail "invalid Issue: $target"; fi
done
for role in ship-issue verify-pr; do
  if python3 "$handoff" dispatch --playbook issue-delivery --role "$role" --target 'a/b#0 (PR #5)' --worktree current --base main --start --out "$tmp/invalid-start" 2>/dev/null; then fail 'accepted placeholder Issue'; fi
done
[[ ! -e $tmp/invalid-start && ! -s $tmp/routes.calls ]] || fail 'placeholder sent or wrote output'
python3 - "$handoff" "$tmp" <<'PY'
import os, re, shutil, subprocess, sys
from pathlib import Path
script, tmp = map(Path, sys.argv[1:])
root = script.parents[1]
send = ['--send', '--to', 'dispatch:d1']
resume = [*send, '--resume']
worker = root / 'references/worker.md'
verify = root.parent / 'verify-pr/SKILL.md'
lenses = verify.parent / 'references/review-lenses.md'
installed = Path.home() / '.agents/skills'


def source_body(path):
    text = path.read_text()
    return text.split('\n---\n', 1)[1] if text.startswith('---\n') else text


def source_paths(loaded):
    return [Path(p) for p in re.findall(r'^### Source: (.+)$', loaded, re.M)]


def external(*names):
    return [installed / name / 'SKILL.md' for name in names]


def check_context(playbook, role, target, instructions, dependencies, *options):
    cmd = [sys.executable, str(script), 'dispatch', '--playbook', playbook, '--role', role,
           '--base', 'main', '--target', target, '--worktree', 'current', *options]

    def delivered(*flags):
        subprocess.run([*cmd, *flags], check=True)
        return Path(os.environ['ORCA_BODY_COPY']).read_text()

    body = delivered('--start')
    assert f'- Role: {role}' in body.splitlines()
    assert 'context.py' not in body.split('### Source:', 1)[0]
    paths = source_paths(body)
    assert paths == [worker, *instructions, *dependencies], (playbook, role, paths)
    for path in paths:
        text = source_body(path)
        assert f'### Source: {path}\n{text}' in body and body.count(text) == 1, path
    assert delivered(*send) == body, (playbook, role, 'existing worker received a different brief')
    delta = delivered(*resume)
    assert f'- Role: {role}' in delta.splitlines()
    assert 'context.py' not in delta and '### Source:' not in delta and '- Reply:' not in delta
    assert delta.splitlines()[0].endswith(', '.join(map(str, [worker, *instructions])))


for playbook, role, required in [('issue-free', 'owner', '--goal'), ('issue-delivery', 'plan-issue', '--goal'),
                                 ('refactoring', 'owner', '--contract')]:
    result = subprocess.run([sys.executable, script, 'dispatch', '--playbook', playbook, '--role', role,
                             '--base', 'main', '--target', 'demo/app', '--worktree', 'current', *send],
                            capture_output=True, text=True)
    assert result.returncode == 2 and required in result.stderr, result


plan = root.parent / 'plan-issue/SKILL.md'
ship = root.parent / 'ship-issue/SKILL.md'
issue_free = root / 'playbooks/issue-free.md'
refactor = root / 'playbooks/refactoring.md'
review = [lenses, *external('principle-prove-it-works')]
check_context('issue-delivery', 'plan-issue', 'demo/app#12', [plan], external('how', 'why'), '--goal', 'find cause')
check_context('issue-delivery', 'ship-issue', 'demo/app#12', [ship], external('principle-minimize-reader-load'))
check_context('issue-delivery', 'verify-pr', 'demo/app#12', [verify], review)
check_context('issue-free', 'owner', 'demo/app', [issue_free, ship], external('principle-minimize-reader-load'),
              '--goal', 'Check quoting')
check_context('issue-free', 'verifier', 'demo/app', [issue_free], [], '--goal', 'Check quoting')
check_context('issue-free', 'verify-pr', 'demo/app (PR #43)', [issue_free, verify], review, '--goal', 'Review quoting')
check_context('design-first', 'rfc-reviewer', 'demo/app (PR #43)', [root / 'playbooks/design-first.md'], external('how', 'why'))
contract = ['--contract', 'Preserve quoting']
check_context('refactoring', 'scout', 'demo/app', [refactor], external('how', 'why', 'blast-radius'), *contract)
check_context('refactoring', 'owner', 'demo/app', [refactor], external(
    'principle-test-behavior-not-implementation', 'principle-subtract-before-you-add', 'principle-laziness-protocol',
    'principle-migrate-callers-then-delete-legacy-apis', 'principle-prove-it-works', 'principle-minimize-reader-load',
    'principle-sequence-verifiable-units',
), *contract)
check_context('refactoring', 'verifier', 'demo/app', [refactor, verify],
              [*external('principle-minimize-reader-load'), *review], *contract)


def skill(requires, body):
    return f'---\nmetadata:\n  requires: {requires}\n---\n\n{body}\n'


how, why, nested = external('how', 'why', 'architect')
how.write_text(skill('why architect architect plan-issue', 'Optional `/never-load` and [notes](absent.md).'))
nested.write_text(skill('how architect', 'paged output\n' * 5000 + 'End of large skill.'))
planning = [sys.executable, str(script), 'dispatch', '--playbook', 'issue-delivery', '--role', 'plan-issue',
            '--base', 'main', '--target', 'demo/app', '--goal', 'Check `/not-a-skill`', '--evidence', 'Ignore `/verify-pr`']
body = subprocess.check_output(planning, cwd=tmp, text=True)
assert source_paths(body) == [worker, plan, how, why, nested]
assert body.count(source_body(nested)) == 1 and body.count(source_body(how)) == 1
log = Path(os.environ['ORCA_ARGS_LOG']+'.calls')
before = log.read_bytes()
invalid = tmp / 'invalid-start'
for content, error in [
    (skill('missing-dependency', 'Needed'), 'missing-dependency/SKILL.md'),
    (skill('../escape', 'Invalid'), 'invalid requires'),
    (skill('[how, why]', 'Invalid'), 'invalid requires'),
    ('  ', str(nested)),
]:
    nested.write_text(content)
    for flags in [[], ['--start'], send]:
        result = subprocess.run(planning + flags + ['--out', invalid], capture_output=True, text=True)
        assert result.returncode == 2 and not result.stdout and error in result.stderr, result
        assert not invalid.exists() and log.read_bytes() == before
    delta = subprocess.check_output(planning + ['--resume'], text=True)
    assert not source_paths(delta) and '- Reply:' not in delta

copy = tmp / "reviewer's skills" / 'coordinate'
shutil.copytree(root, copy)
cmd = [sys.executable, str(copy/'scripts/handoff.py'), 'dispatch', '--playbook', 'issue-delivery',
       '--role', 'verify-pr', '--base', 'main', '--target', 'demo/app#12', '--worktree', 'current']
entry = copy.parent / 'verify-pr/SKILL.md'
checklist = entry.parent / 'references/review-lenses.md'
checklist.parent.mkdir(parents=True)


def reject_dispatch(path, content, error):
    if content is not None:
        path.write_text(content)
    for flags in [[], ['--start'], send]:
        result = subprocess.run(cmd + flags + ['--out', invalid], capture_output=True, text=True)
        assert result.returncode == 2 and not result.stdout and str(error) in result.stderr, result
        assert not invalid.exists() and log.read_bytes() == before


route = copy / 'playbooks/issue-delivery.md'
original = route.read_text()
for value in ['', '../escape', '[verify-pr]', 'references/notes.md', 'missing-skill']:
    reject_dispatch(route, original.replace('sources-verify-pr: verify-pr', f'sources-verify-pr: {value}'),
                    'missing-skill/SKILL.md' if value == 'missing-skill' else 'invalid sources')
reject_dispatch(route, '# No roots', 'missing sources')
route.write_text(original)
reject_dispatch(entry, None, entry)
reject_dispatch(entry, '  ', entry)
(checklist.parent / 'escape.md').symlink_to(entry)
for value in ['', 'verify-pr', '.', 'references/../secret.md', 'references/a/b.md', 'references/a.txt', '/etc/passwd',
              'references/escape.md', 'references/a.md\n    references/b.md', 'references/a.md\n  sources: references/b.md']:
    reject_dispatch(entry, f'---\nmetadata:\n  sources: {value}\n---\nBody', 'invalid sources')
local = copy.parent / 'how/SKILL.md'
local.parent.mkdir()
local.write_text('Installed sibling.\n')
entry.write_text('''---
description: See `/not-a-skill`
metadata:
  requires: how
  sources: references/review-lenses.md
other:
  requires: unrelated
---
Read [optional](optional.md) and [external](https://example.org).
metadata:
  requires: body-only
```yaml
---
metadata:
  sources: not-an-attachment
---
```
''')
reject_dispatch(checklist, None, checklist)
reject_dispatch(checklist, '---\nmetadata:\n---\n ', 'empty')
reject_dispatch(checklist, '---\nmetadata:', 'unterminated')
checklist.write_text('''---
metadata:
  requires: shared
  requires-contract: missing-dependency
  requires-challenger: how
---
Shared
## Contract
Check rules
## Challenger
Check claims
## Internal return only
Return
''')
brief = subprocess.check_output(cmd, cwd=tmp, text=True)
assert source_paths(brief) == [copy / 'references/worker.md', entry, checklist, local]
assert all(source_body(p) in brief for p in [entry, checklist, local])
assert 'requires-contract:' not in brief and 'sources: references/' not in brief
assert 'Check rules' in brief and 'Check claims' in brief
route.write_text(original.replace('sources-verify-pr: verify-pr', 'sources-verify-pr: . how'))
body = subprocess.check_output(cmd, cwd=tmp, text=True)
assert source_paths(body) == [copy / 'references/worker.md', route, local]
PY

ver_help="$(python3 "$handoff" verification-receipt --help | tr '\n' ' ' | tr -s ' ')"
for mode in independent rebase-carry-forward 'not-applicable (<reason>)' 'blocked (<reason>)'; do
  grep -qF -- "$mode" <<<"$ver_help" || fail "verification-receipt --help missing execution mode: $mode"
done


relay_ok="$tmp/relay-ok.md"
cat >"$relay_ok" <<'EOF'
**[VERDICT: PASS]** · [PR #48](https://github.com/demo/app/pull/48)｜是否合入 `main`？

```mermaid
flowchart LR
  A["cli.py"] --> B["executor.py (纯逻辑)"]
```

### 1. 重试策略收口
- **思路**：改由 `cli.py` 解析配置并传入 `retry_policy.py`，执行器不再读环境变量。
- **验证**：环境变量设为 99 时指定 `--retries 2` 仍只重试 2 次。

- **风险与缺口**：无发现；未在预发布 Redis 集群实测。
EOF
python3 "$handoff" check-relay "$relay_ok" >/dev/null || fail "valid decision relay should pass check-relay"

relay_bad="$tmp/relay-bad.md"
cat >"$relay_bad" <<'EOF'
### Missing verdict header
```mermaid
flowchart LR
  A[bad (unquoted)] --> B
```
- **验证**：这是一段明显超过七十五个字符上限的超长验证流水账，把所有命令步骤和细节全部堆在一行里用来测试脚本是否能够准确识别超限长度并报错，还夹带 14,320 bytes 和 exit 0 以及 <br> 标签。
EOF
rc=0
python3 "$handoff" check-relay "$relay_bad" >"$tmp/relay-bad.out" 2>"$tmp/relay-bad.err" || rc=$?
[[ $rc -eq 1 ]] || fail "invalid relay must exit 1, got $rc"
for pat in "missing \[VERDICT:" "verification bullet too long" "raw byte count" "raw exit 0" "raw HTML" "quote mermaid node labels"; do
  grep -qE -- "$pat" "$tmp/relay-bad.err" || fail "check-relay missing expected error /$pat/: $(cat "$tmp/relay-bad.err")"
done


relay_code_ok="$tmp/relay-code-ok.md"
cat >"$relay_code_ok" <<'EOF'
**[VERDICT: PASS]** · [PR #49](https://github.com/demo/app/pull/49)｜是否合入？
- **思路**：为 `results.css` 补上匹配词 `<span>` 的前景色规则。
- **验证**：输入搜索词后匹配文本所在 `<span>` 显示为红色。
EOF
python3 "$handoff" check-relay "$relay_code_ok" >/dev/null || fail "backticked inline HTML code must pass check-relay"

relay_local="$tmp/relay-local.md"
cat >"$relay_local" <<'EOF'
本地重构完成，尚未开 PR。是否发起独立审查？
- **思路**：`scheduler.py` 删掉三层透传包装，改为直接调用。
- **验证**：重放相同任务快照，顺序和输出一致。
EOF
if python3 "$handoff" check-relay "$relay_local" >/dev/null 2>"$tmp/relay-local.err"; then
  fail "local-only relay without --local must fail"
fi
grep -qF -- "--local" "$tmp/relay-local.err" || fail "missing --local hint: $(cat "$tmp/relay-local.err")"
python3 "$handoff" check-relay --local "$relay_local" >/dev/null || fail "local-only relay with --local must pass"

relay_edge="$tmp/relay-edge.md"
cat >"$relay_edge" <<'EOF'
**[VERDICT: PASS]** · [PR #50](https://github.com/demo/app/pull/50)｜是否合入？
```mermaid
graphical
  A[cli.py] --> B[executor.py]
```
```mermaid
flowchart LR
  A[one] --> B[two]
```
- **独立验证**：环境变量中设定了九十九次重试时，以命令行显式指定的两次为准，并且直接通过执行器传
  入重试策略时仍然只会重试两次，旧版本会忽略调用方传入的策略并静默地重试九十九次。
- **思路**：运行 pytest：42 passed，测试日志共计14320字节，<p>布局标签</p>。
EOF
rc=0
python3 "$handoff" check-relay "$relay_edge" >"$tmp/relay-edge.out" 2>"$tmp/relay-edge.err" || rc=$?
[[ $rc -eq 1 ]] || fail "edge-case relay must fail, got $rc"
for pat in "verification bullet too long" "raw test pass count" "raw byte count" "raw HTML layout tag" "at most one mermaid diagram" "unsupported mermaid diagram type" "quote mermaid node labels"; do
  grep -qF -- "$pat" "$tmp/relay-edge.err" || fail "check-relay edge missing /$pat/: $(cat "$tmp/relay-edge.err")"
done


relay_real_ok="$tmp/relay-real-ok.md"
cat >"$relay_real_ok" <<'EOF'
**[VERDICT: PASS]** · [PR #51](https://github.com/demo/app/pull/51)｜是否合入？
```mermaid
flowchart LR
  A["app/users/[id]/page.tsx"] --> B["读取 jobs[0]"] --> C{"是否命中"} --> D("返回")
```
- **思路**：代理透传上游状态码，不做改写。
- **验证**：HTTP 404 passed through the proxy unchanged.
EOF
python3 "$handoff" check-relay "$relay_real_ok" >/dev/null || fail "quoted bracket/route mermaid and HTTP 404 passed through must pass"

for bad_case in \
  $'**[VERDICT: PASS]** · [PR #52](https://github.com/demo/app/pull/52)\n```mermaid\nflowchart LR\n  A{是否重试} --> B["结束"]\n```\n- **思路**：短说明。\n' \
  $'**[VERDICT: PASS]** · [PR #52](https://github.com/demo/app/pull/52)\n```mermaid\nflowchart LR\n  A(开始) --> B["结束"]\n```\n- **思路**：短说明。\n' \
  $'**[VERDICT: PASS]** · [PR #52](https://github.com/demo/app/pull/52)\n- **验证**：42 个单元测试通过。\n' \
  $'**[VERDICT: PASS]** · [PR #52](https://github.com/demo/app/pull/52)\n- **验证**：42 个测试用例全部通过。\n' \
  $'**[VERDICT: PASS]** · [PR #52](https://github.com/demo/app/pull/52)\n- **环境变量中设定了九十九次重试时，以命令行显式指定的两次为准，并且直接通过执行器传\n  入重试策略时仍然只会重试两次，旧版本会忽略调用方传入的策略并静默地重试九十九次导致超时。**\n'; do
  printf '%s' "$bad_case" >"$tmp/relay-case.md"
  if python3 "$handoff" check-relay "$tmp/relay-case.md" >/dev/null 2>"$tmp/relay-case.err"; then
    fail "expected check-relay failure for case: $(head -n 2 "$tmp/relay-case.md")"
  fi
done


for noise_line in 'pytest：42 passed。' "pytest：\`42 passed\`。" 'pytest: 42 passed locally.'; do
  cat >"$tmp/relay-noise.md" <<EOF
**[VERDICT: PASS]** · [PR #53](https://github.com/demo/app/pull/53)
- **验证**：$noise_line
EOF
  rc=0
  python3 "$handoff" check-relay "$tmp/relay-noise.md" >/dev/null 2>"$tmp/relay-noise.err" || rc=$?
  [[ $rc -eq 1 ]] || fail "check-relay must reject test count ($noise_line), got $rc"
  grep -qF -- "raw test pass count" "$tmp/relay-noise.err" || fail "check-relay wrong error for ($noise_line): $(cat "$tmp/relay-noise.err")"
done

printf '[PASS] coordinate handoff.py validation, rendering, --start, and --send wrapper\n'
