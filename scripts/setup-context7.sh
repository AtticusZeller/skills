#!/usr/bin/env bash
# Run Context7 setup, then drop the rule block it appends to Codex AGENTS.md: the
# find-docs skill already carries those instructions and AGENTS.md points to it.
set -euo pipefail

if [[ -s "$HOME/.nvm/nvm.sh" ]]; then
  # shellcheck disable=SC1091
  . "$HOME/.nvm/nvm.sh"
fi

usage() {
  cat <<'EOF'
Usage: setup-context7.sh [--dry-run]

Runs `npx ctx7 setup --cli --claude --codex -y`, then removes the
<!-- context7 --> block from ${CODEX_HOME:-~/.codex}/AGENTS.md. Safe to rerun.
EOF
}

dry_run=false
for arg in "$@"; do
  case "$arg" in
    --dry-run) dry_run=true ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown argument: $arg" >&2; usage >&2; exit 2 ;;
  esac
done

agents="${CODEX_HOME:-$HOME/.codex}/AGENTS.md"
marker='<!-- context7 -->'

if [[ "$dry_run" == true ]]; then
  printf '+ npx ctx7 setup --cli --claude --codex -y\n'
  printf '+ remove the %s block from %s\n' "$marker" "$agents"
  exit 0
fi

npx ctx7 setup --cli --claude --codex -y

if [[ -f "$agents" ]] && grep -qxF "$marker" "$agents"; then
  tmp="$(mktemp)"
  # Blank lines are held back so the ones ctx7 put before its block go with it.
  awk -v m="$marker" '
    $0 == m { skip = !skip; next }
    skip { next }
    /^$/ { blank++; next }
    { while (blank > 0) { print ""; blank-- } print }
  ' "$agents" >"$tmp"
  cat "$tmp" >"$agents"   # keeps the file's mode and any symlink
  rm -f "$tmp"
  echo "Removed the Context7 rule block from $agents"
fi
