#!/usr/bin/env bash
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
remote="$here/remote"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
export REMOTE_MACHINES_DIR="$tmp"
unset UV_DEFAULT_INDEX PIP_INDEX_URL

cat >"$tmp/_defaults.yaml" <<'EOF'
owner: tester
history_off: false
EOF
cat >"$tmp/_grp.yaml" <<'EOF'
history_off: true
work_root: /work
envs:
  py: source /opt/py/bin/activate
  proxy: source /etc/proxy
repos:
  proj: {path: /shared/proj, shared: true, pythonpath: [src, packages/client/src]}
dirs:
  logs: /work/logs
tools: {tmux: true}
EOF
cat >"$tmp/m-train-01.yaml" <<'EOF'
extends: _grp
envs:
  py: source /opt/py2/bin/activate
repos:
  mine: ~/src/mine
EOF
cat >"$tmp/m-infer-01.yaml" <<'EOF'
tools: {tmux: false}
repos:
  app: {path: ~/src/app, shared: true}
dirs: {logs: ~/logs}
EOF
cat >"$tmp/bad-dynamic.yaml" <<'EOF'
gpu_mem_used: 3000
EOF
cat >"$tmp/bad-removed-keys.yaml" <<'EOF'
alias: bad-removed-keys
org: acme
role: train
EOF

fail() { echo "FAIL: $*" >&2; exit 1; }
expect() {
  [[ "$2" == *"$3"* ]] || fail "$1: missing [$3] in [$2]"
}

out="$("$remote" --dry-run run m-train-01 --repo proj --task t1 --env py --env proxy -- echo hi)"
expect "task workdir" "$out" "cd /work/proj/t1"
expect "machine env overrides group" "$out" "source /opt/py2/bin/activate"
expect "env order" "$out" "activate && source /etc/proxy && export PYTHONPATH="
expect "copy first on PYTHONPATH" "$out" "PYTHONPATH=\"\$PWD\"/src:\"\$PWD\"/packages/client/src\"\${PYTHONPATH:+:\$PYTHONPATH}\" && echo hi"
expect "history off from group" "$out" "unset HISTFILE; set +o history"
expect "ssh options" "$out" "ssh -T -o BatchMode=yes -o ConnectTimeout=15 m-train-01"

out="$("$remote" run --dry-run m-train-01 --repo mine -- ls)"
expect "tilde stays expandable" "$out" "cd ~/src/mine"

out="$("$remote" job --dry-run start m-train-01 job1 --repo proj -- sleep 1)"
[[ "$out" != *PYTHONPATH* ]] || fail "shared checkout run must not touch PYTHONPATH"
expect "tmux session" "$out" "tmux new-session -d -s job1"
expect "remain-on-exit" "$out" "remain-on-exit on"
expect "owner tag" "$out" "@owner tester"
expect "log path" "$out" "/work/logs/job1.log"

if "$remote" --dry-run job start m-infer-01 job2 -- sleep 1 >/dev/null 2>&1; then
  fail "job start without tmux must be refused"
fi
if "$remote" --dry-run job ls m-infer-01 >/dev/null 2>&1; then
  fail "job ls without tmux must be refused"
fi

out="$("$remote" job stop m-train-01 job1 --rm-log --dry-run)"
expect "stop checks owner" "$out" "@owner"
expect "stop removes log" "$out" "rm -f /work/logs/job1.log"

if "$remote" --dry-run git push m-train-01 --repo proj --branch b >/dev/null 2>&1; then
  fail "push into a shared repo must be refused"
fi
if "$remote" --dry-run git push m-train-01 --repo mine --branch b --bundle >/dev/null 2>&1; then
  fail "--bundle flag must be removed"
fi
out="$("$remote" git push m-train-01 --repo proj --task t1 --branch feat/x --checkout --dry-run)"
expect "push to own copy" "$out" "git push m-train-01:/work/proj/t1 +refs/heads/feat/x:refs/remotes/laptop/feat/x"
expect "checkout is ff-only" "$out" "merge --ff-only"
out="$("$remote" --dry-run git push m-train-01 --repo mine --branch b)"
expect "home-relative scp path" "$out" "m-train-01:src/mine"

out="$("$remote" --dry-run run m-infer-01 --repo app --task t2 -- ls)"
expect "default work_root" "$out" "cd ~/worktrees/tester/app/t2"
out="$("$remote" --dry-run git push m-infer-01 --repo app --task t2 --branch b)"
expect "default work_root push" "$out" "m-infer-01:worktrees/tester/app/t2"

if "$remote" --dry-run run bad-dynamic -- true >/dev/null 2>&1; then
  fail "unknown (dynamic) keys must be rejected"
fi
if "$remote" --dry-run run bad-removed-keys -- true >/dev/null 2>&1; then
  fail "removed keys (alias/org/role) must be rejected"
fi
if "$remote" --dry-run job start m-train-01 'bad name' -- true >/dev/null 2>&1; then
  fail "job names with spaces must be rejected"
fi

out="$("$remote" probe --dry-run m-train-01 gpu git)"
expect "probe gpu" "$out" "nvidia-smi --query-gpu"
expect "probe git is lock-free" "$out" "--no-optional-locks"

out="$("$remote" probe --dry-run m-infer-01 jobs)"
expect "probe reports tmux unavailable" "$out" "tmux unavailable"

out="$("$remote" --dry-run git clone m-train-01 --repo proj --task t1)"
expect "clone borrows objects" "$out" "git clone --quiet --shared /shared/proj /work/proj/t1"

"$remote" bootstrap --help >/dev/null

echo "remote-machines: all checks passed"
