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
  "${agents_dir}/common.md"
cmp -s "${fresh}/.codex/AGENTS.md" "${tmp_dir}/AGENTS.linux.expected.md" ||
  fail "Rendered Linux AGENTS.md does not preserve template fidelity"
pass "fresh Linux machine handoff is rendered deterministically"

printf '@../.codex/AGENTS.md\n' >"${tmp_dir}/claude.expected"
cmp -s "${fresh}/.claude/CLAUDE.md" "${tmp_dir}/claude.expected" ||
  fail "Claude global import was not installed"
cp "${fresh}/.claude/CLAUDE.md" "${tmp_dir}/claude.before"
printf '@[Shared coding rules](~/.codex/AGENTS.md)\n' >"${tmp_dir}/antigravity.expected"
cmp -s "${fresh}/.gemini/config/AGENTS.md" "${tmp_dir}/antigravity.expected" ||
  fail "Antigravity global import was not installed"
cp "${fresh}/.gemini/config/AGENTS.md" "${tmp_dir}/antigravity.before"

cp "${fresh}/.codex/AGENTS.md" "${tmp_dir}/agents.before"
run_installer "$fresh"
cmp -s "${fresh}/.codex/AGENTS.md" "${tmp_dir}/agents.before" ||
  fail "Second run changed AGENTS.md"
pass "existing handoff files remain unchanged"
cmp -s "${fresh}/.claude/CLAUDE.md" "${tmp_dir}/claude.before" ||
  fail "Second run duplicated the Claude import"
cmp -s "${fresh}/.gemini/config/AGENTS.md" "${tmp_dir}/antigravity.before" ||
  fail "Second run duplicated the Antigravity import"
[[ ! -e "${fresh}/AGENTS.md" ]] ||
  fail "Second run created duplicate home-level instructions"

existing="${tmp_dir}/existing home"
mkdir -p "${existing}/.codex" "${existing}/.claude" "${existing}/.gemini/config"
printf 'Existing directory rules\n' >"${existing}/AGENTS.md"
cp "${existing}/AGENTS.md" "${tmp_dir}/directory.before"
printf 'Custom Codex rules\n' >"${existing}/.codex/AGENTS.md"
printf 'Custom Claude rules' >"${existing}/.claude/CLAUDE.md"
printf 'Custom Antigravity rules' >"${existing}/.gemini/config/AGENTS.md"
run_installer "$existing"
printf 'Custom Codex rules\n' >"${tmp_dir}/codex.custom"
printf 'Custom Claude rules\n@../.codex/AGENTS.md\n' >"${tmp_dir}/claude.custom"
printf 'Custom Antigravity rules\n@[Shared coding rules](~/.codex/AGENTS.md)\n' >"${tmp_dir}/antigravity.custom"
cmp -s "${existing}/.codex/AGENTS.md" "${tmp_dir}/codex.custom" ||
  fail "Existing Codex rules were overwritten"
cmp -s "${existing}/.claude/CLAUDE.md" "${tmp_dir}/claude.custom" ||
  fail "Existing Claude rules were not preserved"
cmp -s "${existing}/.gemini/config/AGENTS.md" "${tmp_dir}/antigravity.custom" ||
  fail "Existing Antigravity rules were not preserved"
cmp -s "${existing}/AGENTS.md" "${tmp_dir}/directory.before" ||
  fail "Existing home-level instructions were changed or removed"
printf '@%s/.codex/AGENTS.md\n' "$existing" >"${existing}/.claude/CLAUDE.md"
cp "${existing}/.claude/CLAUDE.md" "${tmp_dir}/claude.absolute"
printf '@[Custom label](%s/.codex/AGENTS.md)\n' "$existing" >"${existing}/.gemini/config/AGENTS.md"
cp "${existing}/.gemini/config/AGENTS.md" "${tmp_dir}/antigravity.absolute"
run_installer "$existing"
cmp -s "${existing}/.claude/CLAUDE.md" "${tmp_dir}/claude.absolute" ||
  fail "Existing absolute import was duplicated"
cmp -s "${existing}/.gemini/config/AGENTS.md" "${tmp_dir}/antigravity.absolute" ||
  fail "Existing Antigravity absolute import was duplicated"
printf '@~/.codex/AGENTS.md\n' >"${existing}/.claude/CLAUDE.md"
cp "${existing}/.claude/CLAUDE.md" "${tmp_dir}/claude.tilde"
printf '@[Home rules](~/.codex/AGENTS.md)\n' >"${existing}/.gemini/config/AGENTS.md"
cp "${existing}/.gemini/config/AGENTS.md" "${tmp_dir}/antigravity.tilde"
run_installer "$existing"
cmp -s "${existing}/.claude/CLAUDE.md" "${tmp_dir}/claude.tilde" ||
  fail "Existing home-relative import was duplicated"
cmp -s "${existing}/.gemini/config/AGENTS.md" "${tmp_dir}/antigravity.tilde" ||
  fail "Existing Antigravity home-relative import was duplicated"
printf '@../../.codex/AGENTS.md\n' >"${existing}/.gemini/config/AGENTS.md"
run_installer "$existing"
printf '@../../.codex/AGENTS.md\n\n@[Shared coding rules](~/.codex/AGENTS.md)\n' >"${tmp_dir}/antigravity.bare-at"
cmp -s "${existing}/.gemini/config/AGENTS.md" "${tmp_dir}/antigravity.bare-at" ||
  fail "Bare @path reference should still receive an inline Antigravity import"
printf 'Custom before\n@[Custom label](../../.codex/AGENTS.md)\nCustom after\n' >"${existing}/.gemini/config/AGENTS.md"
cp "${existing}/.gemini/config/AGENTS.md" "${tmp_dir}/antigravity.relative.before"
run_installer "$existing" --dry-run
cmp -s "${existing}/.gemini/config/AGENTS.md" "${tmp_dir}/antigravity.relative.before" ||
  fail "Dry run upgraded relative Antigravity import"
run_installer "$existing"
printf 'Custom before\n@[Custom label](~/.codex/AGENTS.md)\nCustom after\n' >"${tmp_dir}/antigravity.relative.upgraded"
cmp -s "${existing}/.gemini/config/AGENTS.md" "${tmp_dir}/antigravity.relative.upgraded" ||
  fail "Relative Antigravity import was not upgraded in place to ~/.codex/AGENTS.md"
run_installer "$existing"
cmp -s "${existing}/.gemini/config/AGENTS.md" "${tmp_dir}/antigravity.relative.upgraded" ||
  fail "Second run modified upgraded Antigravity import"
pass "shared global instructions preserve custom rules and existing imports"

macos="${tmp_dir}/macos"
mkdir -p "$macos"
run_installer "$macos" --platform macos
expected_agents "${tmp_dir}/AGENTS.macos.expected.md" "# macOS Execution Notes" \
  "${agents_dir}/macos.md" "${agents_dir}/common.md"
cmp -s "${macos}/.codex/AGENTS.md" "${tmp_dir}/AGENTS.macos.expected.md" ||
  fail "Rendered macOS AGENTS.md does not preserve template fidelity"
pass "macOS handoff is rendered deterministically"

if run_installer "${tmp_dir}/fresh" --platform windows >/dev/null 2>&1; then
  fail "Installer accepted an unsupported platform"
fi
pass "unsupported platforms are rejected"

dry_run="${tmp_dir}/dry-run"
mkdir -p "$dry_run"
run_installer "$dry_run" --dry-run
[[ ! -e "${dry_run}/AGENTS.md" && ! -e "${dry_run}/README.md" ]] ||
  fail "Dry run wrote handoff files"
[[ ! -e "${dry_run}/.codex" && ! -e "${dry_run}/.claude" && ! -e "${dry_run}/.gemini" ]] ||
  fail "Dry run wrote global configuration"
printf 'Custom Claude rules' >"${existing}/.claude/CLAUDE.md"
cp "${existing}/.claude/CLAUDE.md" "${tmp_dir}/claude.dry-run"
printf 'Custom Antigravity rules' >"${existing}/.gemini/config/AGENTS.md"
cp "${existing}/.gemini/config/AGENTS.md" "${tmp_dir}/antigravity.dry-run"
run_installer "$existing" --dry-run
cmp -s "${existing}/.claude/CLAUDE.md" "${tmp_dir}/claude.dry-run" ||
  fail "Dry run appended an import to existing Claude rules"
cmp -s "${existing}/.gemini/config/AGENTS.md" "${tmp_dir}/antigravity.dry-run" ||
  fail "Dry run appended an import to existing Antigravity rules"
pass "handoff dry run does not write files"

symlink_home="${tmp_dir}/symlink-home"
mkdir -p "${symlink_home}/.codex" "${symlink_home}/.gemini/config"
printf 'Shared rules\n' >"${symlink_home}/.codex/AGENTS.md"
ln -s "../../.codex/AGENTS.md" "${symlink_home}/.gemini/config/AGENTS.md"
if run_installer "$symlink_home" >/dev/null 2>&1; then
  fail "Installer should refuse to modify symlinked Antigravity AGENTS.md"
fi
cmp -s "${symlink_home}/.codex/AGENTS.md" <(printf 'Shared rules\n') ||
  fail "Symlink refusal still modified target AGENTS.md"
pass "symlinked Antigravity AGENTS.md is refused without modifying target"

printf '[PASS] machine handoff regression suite completed\n'
