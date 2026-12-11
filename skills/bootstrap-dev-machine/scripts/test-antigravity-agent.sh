#!/usr/bin/env bash
set -euo pipefail
script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT
installer="${script_dir}/install-antigravity-agent.sh"
target="${tmp_dir}/gemini/config/agents"
bash "$installer" --config-dir "$target" --dry-run
[[ ! -e "$target" ]]
bash "$installer" --config-dir "$target"
cmp "${script_dir}/../assets/antigravity/minimal.md" "${target}/minimal.md"
bash "$installer" --config-dir "$target"
cmp "${script_dir}/../assets/antigravity/minimal.md" "${target}/minimal.md"
printf 'custom: true\n' > "${target}/minimal.md"
bash "$installer" --config-dir "$target"
[[ "$(cat "${target}/minimal.md")" == 'custom: true' ]]
printf '[PASS] Antigravity minimal agent fidelity, dry run, idempotency and preservation\n'
