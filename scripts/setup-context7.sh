#!/usr/bin/env bash
# Run Context7 setup, then drop the rules it writes for Codex and Claude Code: the
# find-docs skill already carries those instructions and AGENTS.md says when to use it.
set -euo pipefail

if [[ -s "$HOME/.nvm/nvm.sh" ]]; then
  # shellcheck disable=SC1091
  . "$HOME/.nvm/nvm.sh"
fi

usage() {
  cat <<'EOF'
Usage: setup-context7.sh [--dry-run]

Runs `npx -y ctx7 setup --cli --claude --codex -y`, removes the
<!-- context7 --> block from ${CODEX_HOME:-~/.codex}/AGENTS.md and the rule file
${CLAUDE_CONFIG_DIR:-~/.claude}/rules/context7.md, and links
~/.gemini/config/skills/find-docs -> ../../../.agents/skills/find-docs when
~/.agents/skills/find-docs exists. Safe to rerun.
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
claude_rule="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/rules/context7.md"
ag_skills_dir="${HOME}/.gemini/config/skills"
ag_find_docs="${ag_skills_dir}/find-docs"
find_docs_source="${HOME}/.agents/skills/find-docs"
find_docs_target='../../../.agents/skills/find-docs'
marker='<!-- context7 -->'

if [[ "$dry_run" == true ]]; then
  printf '+ npx -y ctx7 setup --cli --claude --codex -y\n'
  printf '+ remove the %s block from %s\n' "$marker" "$agents"
  printf '+ rm -f %s\n' "$claude_rule"
  printf '+ link %s -> %s when %s exists\n' "$ag_find_docs" "$find_docs_target" "$find_docs_source"
  exit 0
fi

new_agents=false
if [[ ! -e "$agents" && ! -L "$agents" ]]; then
  new_agents=true
fi
npx -y ctx7 setup --cli --claude --codex -y

if [[ -e "$claude_rule" ]]; then
  rm -f "$claude_rule"
  echo "Removed $claude_rule"
fi

if [[ -f "$agents" ]] && grep -qxF "$marker" "$agents"; then
  tmp="$(mktemp)"
  trap 'rm -f "$tmp"' EXIT
  # Blank lines are held back so the ones ctx7 put before its block go with it.
  awk -v m="$marker" '
    $0 == m { skip = !skip; next }
    skip { next }
    /^$/ { blank++; next }
    { while (blank > 0) { print ""; blank-- } print }
    END { if (skip) { print "Incomplete Context7 block in " FILENAME > "/dev/stderr"; exit 1 } }
  ' "$agents" >"$tmp"
  if [[ "$new_agents" == true && ! -s "$tmp" && ! -L "$agents" ]]; then
    rm -- "$agents"
  else
    cat "$tmp" >"$agents"
  fi
  echo "Removed the Context7 rule block from $agents"
fi

if [[ -e "$find_docs_source" ]]; then
  if [[ -L "$ag_find_docs" && ! -e "$ag_find_docs" ]]; then
    rm -f "$ag_find_docs"
  fi
  if [[ ! -e "$ag_find_docs" && ! -L "$ag_find_docs" ]]; then
    mkdir -p "$ag_skills_dir"
    ln -s "$find_docs_target" "$ag_find_docs"
    echo "Linked $ag_find_docs -> $find_docs_target"
  fi
fi
