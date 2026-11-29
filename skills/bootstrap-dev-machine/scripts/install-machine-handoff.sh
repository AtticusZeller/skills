#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
agents_dir="${script_dir}/../assets/agents"

target_home="${HOME}"
platform=linux
dry_run=false

usage() {
  cat <<'EOF'
Usage: install-machine-handoff.sh [options]

Install the shared Codex/Claude global instructions.
Create ~/.codex/AGENTS.md only when absent.
Preserve existing global instructions and Claude rules; add one Claude import.

Options:
  --target-home <dir>     Home directory receiving the files (default: $HOME)
  --platform <name>       Template set: linux, macos or windows (default: linux)
  --dry-run               Report changes without writing files
  -h, --help              Show this help
EOF
}

info() {
  printf '[INFO] %s\n' "$*"
}

die() {
  printf '[ERROR] %s\n' "$*" >&2
  exit 1
}

require_value() {
  local option="$1"
  local remaining="$2"
  ((remaining >= 2)) || {
    printf '[ERROR] %s requires a value\n' "$option" >&2
    usage >&2
    exit 2
  }
}

while (($#)); do
  case "$1" in
    --target-home)
      require_value "$1" "$#"
      target_home="$2"
      shift 2
      ;;
    --platform)
      require_value "$1" "$#"
      platform="$2"
      shift 2
      ;;
    --dry-run)
      dry_run=true
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      printf '[ERROR] Unknown option: %s\n' "$1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

[[ -d "$target_home" ]] || die "Target home is not a directory: ${target_home}"
target_home="$(cd "$target_home" && pwd)"
[[ -w "$target_home" ]] || die "Target home is not writable: ${target_home}"

case "$platform" in
  linux)
    title="# System Execution Notes"
    parts=("${agents_dir}/unix.md" "${agents_dir}/common.md")
    ;;
  macos)
    title="# macOS Execution Notes"
    parts=("${agents_dir}/macos.md" "${agents_dir}/unix.md" "${agents_dir}/common.md")
    ;;
  windows)
    title="# System Execution Notes"
    parts=("${agents_dir}/windows.md" "${agents_dir}/common.md")
    ;;
  *)
    die "Unsupported platform: ${platform}"
    ;;
esac

tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT

render_agents() {
  local output="$1"
  shift
  local part line=""

  {
    printf '%s\n' "$title"
    for part in "$@"; do
      [[ -f "$part" ]] || die "Missing handoff template: ${part}"
      printf '\n'
      while IFS= read -r line || [[ -n "$line" ]]; do
        printf '%s\n' "${line%$'\r'}"
      done <"$part"
    done
  } >"$output"
}

agents_rendered="${tmp_dir}/AGENTS.md"
render_agents "$agents_rendered" "${parts[@]}"

install_if_absent() {
  local source="$1"
  local destination="$2"

  if [[ -e "$destination" || -L "$destination" ]]; then
    info "skipped existing ${destination}"
    return
  fi
  if [[ "$dry_run" == true ]]; then
    info "would create ${destination}"
    return
  fi
  install -m 0644 "$source" "$destination"
  info "installed ${destination}"
}

codex_agents="${target_home}/.codex/AGENTS.md"
claude_rules="${target_home}/.claude/CLAUDE.md"
claude_import='@../.codex/AGENTS.md'
if [[ "$dry_run" != true ]]; then
  mkdir -p "${target_home}/.codex" "${target_home}/.claude"
fi
install_if_absent "$agents_rendered" "$codex_agents"
if [[ -f "$claude_rules" ]] && {
  grep -Fxq "$claude_import" "$claude_rules" ||
  grep -Fxq "@${codex_agents}" "$claude_rules" ||
  grep -Fxq '@~/.codex/AGENTS.md' "$claude_rules";
}; then
  info "Claude already imports ${codex_agents}"
elif [[ "$dry_run" == true ]]; then
  info "would append ${claude_import} to ${claude_rules}"
else
  [[ ! -e "$claude_rules" || -f "$claude_rules" ]] || die "Not a regular file: ${claude_rules}"
  if [[ -s "$claude_rules" ]]; then
    printf '\n' >>"$claude_rules"
  fi
  printf '%s\n' "$claude_import" >>"$claude_rules"
  info "Claude now imports ${codex_agents}"
fi

if [[ "$dry_run" == true ]]; then
  info "Dry run completed; no handoff files were changed"
else
  info "Machine handoff installation completed"
fi
