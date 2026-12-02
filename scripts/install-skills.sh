#!/usr/bin/env bash
# Install every global and skillset skill listed in manifests/skills.json, and remove
# global or skillset copies that the manifest no longer places there.
set -euo pipefail

if [[ -s "$HOME/.nvm/nvm.sh" ]]; then
  # shellcheck disable=SC1091
  . "$HOME/.nvm/nvm.sh"
fi

usage() {
  cat <<'EOF'
Usage: install-skills.sh [--dry-run] [--skip-context7-setup]

Installs scope "global" skills to ~/.agents/skills, ~/.claude/skills, and
~/.gemini/config/skills, and each scope "skillset" group to
$SKILLSETS_DIR/<group> (default ~/skillsets). Bundles are installed per
repository with scripts/install-bundle.sh.

Global copies of skills whose scope is not global, and skillset copies no longer in
their group, are removed with `npx -y skills remove`.
EOF
}

dry_run=false
run_context7=true
for arg in "$@"; do
  case "$arg" in
    --dry-run) dry_run=true ;;
    --skip-context7-setup) run_context7=false ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown argument: $arg" >&2; usage >&2; exit 2 ;;
  esac
done

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
manifest_cli=(node "$repo_root/scripts/skills-manifest.mjs")
skillsets_dir="${SKILLSETS_DIR:-$HOME/skillsets}"
agent_args=(-a codex -a claude-code -a pi -a antigravity)

run_cmd() {
  if [[ "$dry_run" == true ]]; then
    printf '+'
    printf ' %q' "$@"
    printf '\n'
  else
    "$@" </dev/null   # npx must not drain the manifest loop on stdin
  fi
}

run_in() {   # dir command...
  local dir="$1"
  shift
  if [[ "$dry_run" == true ]]; then
    printf '+ (cd %q &&' "$dir"
    printf ' %q' "$@"
    printf ')\n'
  else
    mkdir -p "$dir"
    (cd "$dir" && "$@" </dev/null)
  fi
}

add_args() {   # source skill,skill -> sets args for npx -y skills add (no mapfile: macOS bash 3.2)
  local source="$1" names="$2" name
  local -a skill_names
  if [[ "$source" == personal ]]; then
    args=("$repo_root" --full-depth)
  else
    args=("$source")
  fi
  IFS=, read -r -a skill_names <<<"$names"
  for name in "${skill_names[@]}"; do
    args+=(--skill "$name")
  done
}

lock_names() {   # skills-lock.json -> installed skill names
  node -e 'const l = JSON.parse(require("fs").readFileSync(process.argv[1], "utf8"));
    for (const n of Object.keys(l.skills ?? {})) console.log(n);' "$1"
}

while read -r name; do
  if [[ -e "$HOME/.agents/skills/$name" || -e "$HOME/.claude/skills/$name" || -e "$HOME/.gemini/config/skills/$name" ]]; then
    run_cmd npx -y skills remove "$name" -g -y
  fi
done < <("${manifest_cli[@]}" relocated)

while IFS=$'\t' read -r _ source names; do
  add_args "$source" "$names"
  run_cmd npx -y skills add "${args[@]}" -g "${agent_args[@]}" -y
done < <("${manifest_cli[@]}" installs global)

while read -r group; do
  dir="$skillsets_dir/$group"
  if [[ -f "$dir/skills-lock.json" ]]; then
    members="$("${manifest_cli[@]}" members "$group")"
    while read -r name; do
      grep -qxF "$name" <<<"$members" || run_in "$dir" npx -y skills remove "$name" -y
    done < <(lock_names "$dir/skills-lock.json")
  fi
  while IFS=$'\t' read -r _ source names; do
    add_args "$source" "$names"
    run_in "$dir" npx -y skills add "${args[@]}" "${agent_args[@]}" -y
  done < <("${manifest_cli[@]}" installs skillset "$group")
done < <("${manifest_cli[@]}" skillsets)

if [[ "$run_context7" == true ]]; then
  run_cmd bash "$repo_root/scripts/setup-context7.sh"
fi
