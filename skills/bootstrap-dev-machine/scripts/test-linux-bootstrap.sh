#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
bootstrap="${script_dir}/bootstrap-dev-machine.sh"
tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT

fail() {
  printf '[FAIL] %s\n' "$*" >&2
  exit 1
}

pass() {
  printf '[PASS] %s\n' "$*"
}

bash -n "$bootstrap"
bash -n "${script_dir}/check-dev-machine.sh"

fake_bin="${tmp_dir}/bin"
mkdir -p "$fake_bin"
cat >"${fake_bin}/uname" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == "-s" ]]; then
  printf 'Darwin\n'
else
  printf 'Darwin\n'
fi
EOF
chmod +x "${fake_bin}/uname"

PATH="${fake_bin}:${PATH}" bash "$bootstrap" --help >/dev/null ||
  fail "--help should work regardless of host OS"
pass "Linux bootstrap --help works on non-Linux hosts"

set +e
err_out="$(PATH="${fake_bin}:${PATH}" bash "$bootstrap" --dry-run 2>&1)"
status=$?
set -e
((status != 0)) || fail "Linux bootstrap should refuse to run on Darwin"
grep -Fq 'requires Linux' <<<"$err_out" ||
  fail "Linux bootstrap refusal should state Linux is required, got: ${err_out}"
grep -Fq 'bootstrap-dev-machine-macos.sh' <<<"$err_out" ||
  fail "Linux bootstrap refusal should point to bootstrap-dev-machine-macos.sh, got: ${err_out}"
pass "Linux bootstrap rejects non-Linux hosts with macOS entry point hint"

printf '[PASS] Linux bootstrap regression suite completed\n'
