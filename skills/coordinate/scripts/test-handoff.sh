#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
handoff="${script_dir}/handoff.py"
worker_md="$(cd "${script_dir}/.." && pwd)/references/worker.md"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

fail() { printf '[FAIL] %s\n' "$*" >&2; exit 1; }

sha1="0123456789abcdef0123456789abcdef01234567"
sha2="fedcba9876543210fedcba9876543210fedcba98"
sha3="aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"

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
grep -qxF "Read ${worker_md} before anything else." "$out_disp" || fail "missing worker.md kickoff line"
grep -qxF "  - Run: Test invalid SHA rejection and --send failure preservation" "$out_disp" || fail "missing Run scope"
grep -qxF "  - Audit: $sha1 -> /tmp/run.log" "$out_disp" || fail "missing Audit scope"
grep -qxF "subject=[dispatch] issue-delivery/verify-pr AtticusZeller/skills#103 (PR #104)" <<<"$meta" || fail "bad dispatch subject: $meta"

if python3 "$handoff" dispatch --playbook issue-delivery --role verify-pr --target "a/b#1" --base main --worktree /tmp/wt 2>/dev/null; then
  fail "verify-pr dispatch without --run must fail"
fi
if python3 "$handoff" dispatch --playbook issue-delivery --role scout --target "a/b#1" --base main --worktree /tmp/wt 2>/dev/null; then
  fail "invalid role for issue-delivery must fail"
fi

ref_disp="$(python3 "$handoff" dispatch \
  --playbook refactoring \
  --role owner \
  --target "a/b#2" \
  --base main \
  --worktree /tmp/wt \
  --contract "Preserve CLI exit codes")"
grep -qxF -- "- Pinned Contract & Target Shape: Preserve CLI exit codes" <<<"$ref_disp" || fail "missing refactoring contract"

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
  --layered-audit "Clean" \
  --runs "Carry-forward" \
  --owner-artifacts "None." \
  --visuals "N/A — CLI only" \
  --gaps "None." \
  --findings "None." \
  --decision "Ready to merge")"
grep -qxF -- "- Head SHA / Patch ID: \`$sha1\` | \`$sha2\` (rebase_of: \`$sha3\`)" <<<"$ver_out" || fail "missing rebase_of"

if python3 "$handoff" verification-receipt --playbook issue-delivery --verdict PASS --head-sha "$sha1" --patch-id "$sha2" --gates "CI green" --execution "blocked (no GPU)" --layered-audit a --runs r --owner-artifacts o --visuals v --gaps g --findings f --decision d 2>/dev/null; then
  fail "PASS with blocked execution must fail"
fi
if python3 "$handoff" verification-receipt --playbook issue-delivery --verdict PASS --head-sha "$sha1" --patch-id "$sha2" --gates "CI green" --execution rebase-carry-forward --layered-audit a --runs r --owner-artifacts o --visuals v --gaps g --findings f --decision d 2>/dev/null; then
  fail "rebase-carry-forward without --rebase-of must fail"
fi

stop_out="$(python3 "$handoff" stop-the-line --blocked "GPU smoke" --evidence "CUDA OOM" --options "1) smaller batch | 2) stub" --need "Pick option")"
grep -qxF "[STOP-THE-LINE]" <<<"$stop_out" || fail "missing STOP-THE-LINE header"

cat >"$tmp/orca-stub" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$@" >"$ORCA_ARGS_LOG"
body_file=""
while (($#)); do
  if [[ "$1" == "--body-file" || "$1" == "--spec-file" ]]; then body_file="$2"; shift 2; continue; fi
  shift
done
[[ -f "$body_file" ]] && cp "$body_file" "$ORCA_BODY_COPY"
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

start_dry="$(ORCA_CLI_COMMAND="$tmp/orca-stub" python3 "$handoff" dispatch   --playbook issue-delivery --role ship-issue --target "a/b#1" --base main --worktree current   --start --dry-run -- --environment local --worktree current --agent antigravity)"
grep -qF "orchestration worker-start --spec-file '<temp-spec-file>' --environment local --worktree current --agent antigravity" <<<"$start_dry" || fail "bad --start dry-run: $start_dry"

ORCA_CLI_COMMAND="$tmp/orca-stub" ORCA_ARGS_LOG="$tmp/start-args.log" ORCA_BODY_COPY="$tmp/start-spec.md"   python3 "$handoff" dispatch   --playbook issue-delivery --role ship-issue --target "a/b#1" --base main --worktree current   --start --out "$tmp/spec-out.md" -- --environment local --worktree current --agent antigravity
grep -qxF "worker-start" "$tmp/start-args.log" || fail "missing worker-start verb"
grep -qxF -- "--spec-file" "$tmp/start-args.log" || fail "missing --spec-file"
grep -qxF "antigravity" "$tmp/start-args.log" || fail "missing passthrough agent"
cmp "$tmp/spec-out.md" "$tmp/start-spec.md" || fail "spec file mismatch"

if python3 "$handoff" dispatch --playbook issue-delivery --role ship-issue --target "a/b#1" --base main --worktree current --start --send 2>/dev/null; then
  fail "--start and --send together must fail"
fi

printf '[PASS] coordinate handoff.py validation, rendering, --start, and --send wrapper\n'
