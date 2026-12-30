#!/usr/bin/env bash
# Install skill bundles from manifests/skills.json into one repository or directory.
set -euo pipefail

if [[ -s "$HOME/.nvm/nvm.sh" ]]; then
  # shellcheck disable=SC1091
  . "$HOME/.nvm/nvm.sh"
fi

usage() {
  cat <<'EOF'
Usage: install-bundle.sh [--target <dir>] [--dry-run] <bundle>...
       install-bundle.sh --list

Installs each bundle's skills into <dir> (default: the current directory) as
project skills: .agents/skills (Codex, Pi, Antigravity), .claude/skills (Claude Code) and
skills-lock.json. Commit them with the repository; `npx -y skills install` restores
them from skills-lock.json. Personal skills are taken from AtticusZeller/skills
so the lock file stays portable.
EOF
}

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
manifest_cli=(node "$repo_root/scripts/skills-manifest.mjs")
agent_args=(-a codex -a claude-code -a pi -a antigravity)

dry_run=false
target="$PWD"
bundles=()
while (($#)); do
  case "$1" in
    --target)
      (($# >= 2)) || { echo "--target requires a directory" >&2; exit 2; }
      target="$2"
      shift
      ;;
    --dry-run) dry_run=true ;;
    --list)
      bundle_list="$("${manifest_cli[@]}" bundles)"
      printf '%-12s %-40s %s\n' BUNDLE SKILLS DESCRIPTION
      while IFS=$'\t' read -r name description names; do
        [[ -n "$name" ]] || continue
        printf '%-12s %-40s %s\n' "$name" "${names//,/ }" "$description"
      done <<<"$bundle_list"
      exit 0
      ;;
    -h|--help) usage; exit 0 ;;
    -*) echo "Unknown argument: $1" >&2; usage >&2; exit 2 ;;
    *) bundles+=("$1") ;;
  esac
  shift
done

((${#bundles[@]})) || { usage >&2; exit 2; }
known="$("${manifest_cli[@]}" bundles | cut -f1)"
for bundle in "${bundles[@]}"; do
  grep -qxF "$bundle" <<<"$known" || { echo "Unknown bundle: $bundle (see --list)" >&2; exit 2; }
done

bundle_rows="$("${manifest_cli[@]}" installs bundle "${bundles[@]}")"
if [[ "$dry_run" != true ]]; then
  mkdir -p "$target"
fi
target="$(cd "$target" 2>/dev/null && pwd || printf '%s' "$target")"

while IFS=$'\t' read -r _ source names; do
  [[ -n "$source" ]] || continue
  args=()
  if [[ "$source" == personal ]]; then
    args=(AtticusZeller/skills --full-depth)
  else
    args=("$source")
  fi
  IFS=, read -r -a skill_names <<<"$names"
  for name in "${skill_names[@]}"; do
    args+=(--skill "$name")
  done
  if [[ "$dry_run" == true ]]; then
    printf '+ (cd %q &&' "$target"
    printf ' %q' npx -y skills add "${args[@]}" "${agent_args[@]}" -y
    printf ')\n'
  else
    (cd "$target" && npx -y skills add "${args[@]}" "${agent_args[@]}" -y </dev/null)
  fi
done <<<"$bundle_rows"
