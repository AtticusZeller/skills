#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
installer="${script_dir}/install-machine-handoff.sh"
agents_dir="${script_dir}/../assets/agents"
tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT

fail() {
  printf '[FAIL] %s\n' "$*" >&2
  exit 1
}

pass() {
  printf '[PASS] %s\n' "$*"
}

expected_agents() {
  local output="$1"
  local title="$2"
  shift 2
  local part
  {
    printf '%s\n' "$title"
    for part in "$@"; do
      printf '\n'
      tr -d '\r' <"$part"
    done
  } >"$output"
}

run_installer() {
  local target="$1"
  shift
  bash "$installer" --target-home "$target" "$@"
}

fresh="${tmp_dir}/fresh"
mkdir -p "$fresh"
run_installer "$fresh"
[[ -f "${fresh}/.codex/AGENTS.md" && ! -e "${fresh}/README.md" ]] ||
  fail "Fresh handoff files were not created"
[[ ! -e "${fresh}/AGENTS.md" ]] ||
  fail "Installer created duplicate home-level instructions"
expected_agents "${tmp_dir}/AGENTS.linux.expected.md" "# System Execution Notes" \
  "${agents_dir}/unix.md" "${agents_dir}/common.md"
cmp -s "${fresh}/.codex/AGENTS.md" "${tmp_dir}/AGENTS.linux.expected.md" ||
  fail "Rendered Linux AGENTS.md does not preserve template fidelity"
pass "fresh Linux machine handoff is rendered deterministically"

printf '@../.codex/AGENTS.md\n' >"${tmp_dir}/claude.expected"
cmp -s "${fresh}/.claude/CLAUDE.md" "${tmp_dir}/claude.expected" ||
  fail "Claude global import was not installed"
cp "${fresh}/.claude/CLAUDE.md" "${tmp_dir}/claude.before"

cp "${fresh}/.codex/AGENTS.md" "${tmp_dir}/agents.before"
run_installer "$fresh"
cmp -s "${fresh}/.codex/AGENTS.md" "${tmp_dir}/agents.before" ||
  fail "Second run changed AGENTS.md"
pass "existing handoff files remain unchanged"
cmp -s "${fresh}/.claude/CLAUDE.md" "${tmp_dir}/claude.before" ||
  fail "Second run duplicated the Claude import"
[[ ! -e "${fresh}/AGENTS.md" ]] ||
  fail "Second run created duplicate home-level instructions"

existing="${tmp_dir}/existing home"
mkdir -p "${existing}/.codex" "${existing}/.claude"
printf 'Existing directory rules\n' >"${existing}/AGENTS.md"
cp "${existing}/AGENTS.md" "${tmp_dir}/directory.before"
printf 'Custom Codex rules\n' >"${existing}/.codex/AGENTS.md"
printf 'Custom Claude rules' >"${existing}/.claude/CLAUDE.md"
run_installer "$existing"
printf 'Custom Codex rules\n' >"${tmp_dir}/codex.custom"
printf 'Custom Claude rules\n@../.codex/AGENTS.md\n' >"${tmp_dir}/claude.custom"
cmp -s "${existing}/.codex/AGENTS.md" "${tmp_dir}/codex.custom" ||
  fail "Existing Codex rules were overwritten"
cmp -s "${existing}/.claude/CLAUDE.md" "${tmp_dir}/claude.custom" ||
  fail "Existing Claude rules were not preserved"
cmp -s "${existing}/AGENTS.md" "${tmp_dir}/directory.before" ||
  fail "Existing home-level instructions were changed or removed"
printf '@%s/.codex/AGENTS.md\n' "$existing" >"${existing}/.claude/CLAUDE.md"
cp "${existing}/.claude/CLAUDE.md" "${tmp_dir}/claude.absolute"
run_installer "$existing"
cmp -s "${existing}/.claude/CLAUDE.md" "${tmp_dir}/claude.absolute" ||
  fail "Existing absolute import was duplicated"
printf '@~/.codex/AGENTS.md\n' >"${existing}/.claude/CLAUDE.md"
cp "${existing}/.claude/CLAUDE.md" "${tmp_dir}/claude.tilde"
run_installer "$existing"
cmp -s "${existing}/.claude/CLAUDE.md" "${tmp_dir}/claude.tilde" ||
  fail "Existing home-relative import was duplicated"
pass "shared global instructions preserve custom rules and existing imports"

macos="${tmp_dir}/macos"
mkdir -p "$macos"
run_installer "$macos" --platform macos
expected_agents "${tmp_dir}/AGENTS.macos.expected.md" "# macOS Execution Notes" \
  "${agents_dir}/macos.md" "${agents_dir}/unix.md" "${agents_dir}/common.md"
cmp -s "${macos}/.codex/AGENTS.md" "${tmp_dir}/AGENTS.macos.expected.md" ||
  fail "Rendered macOS AGENTS.md does not preserve template fidelity"
pass "macOS handoff is rendered deterministically"

windows="${tmp_dir}/windows"
mkdir -p "$windows"
run_installer "$windows" --platform windows
expected_agents "${tmp_dir}/AGENTS.windows.expected.md" "# System Execution Notes" \
  "${agents_dir}/windows.md" "${agents_dir}/common.md"
cmp -s "${windows}/.codex/AGENTS.md" "${tmp_dir}/AGENTS.windows.expected.md" ||
  fail "Rendered Windows AGENTS.md does not preserve template fidelity"
cmp -s "${windows}/.claude/CLAUDE.md" "${tmp_dir}/claude.expected" ||
  fail "Windows handoff did not install the Claude global import"
if grep -q $'\r' "${windows}/.codex/AGENTS.md"; then
  fail "Rendered Windows handoff contains CRLF line endings"
fi
if run_installer "${tmp_dir}/fresh" --platform unsupported >/dev/null 2>&1; then
  fail "Installer accepted an unsupported platform"
fi
pass "Windows handoff is rendered deterministically"

dry_run="${tmp_dir}/dry-run"
mkdir -p "$dry_run"
run_installer "$dry_run" --dry-run
[[ ! -e "${dry_run}/AGENTS.md" && ! -e "${dry_run}/README.md" ]] ||
  fail "Dry run wrote handoff files"
[[ ! -e "${dry_run}/.codex" && ! -e "${dry_run}/.claude" ]] ||
  fail "Dry run wrote global configuration"
printf 'Custom Claude rules' >"${existing}/.claude/CLAUDE.md"
cp "${existing}/.claude/CLAUDE.md" "${tmp_dir}/claude.dry-run"
run_installer "$existing" --dry-run
cmp -s "${existing}/.claude/CLAUDE.md" "${tmp_dir}/claude.dry-run" ||
  fail "Dry run appended an import to existing Claude rules"
pass "handoff dry run does not write files"

printf '[PASS] machine handoff regression suite completed\n'
