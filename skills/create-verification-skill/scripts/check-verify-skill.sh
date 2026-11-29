#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: check-verify-skill.sh SKILL_DIR

Check the structure of a generated verify-<repo> skill. It prints every problem it finds and
exits 1 if there are any:

- SKILL.md frontmatter names the directory and has a description
- the sections Launch, Doctor, Drive, Evidence, Cleanup, Helpers, Human checks exist
- no FILL: marker is left anywhere in the skill
- agents/openai.yaml exists
- features/README.md links every feature file, and every link resolves
- each feature file has the H2s Sub-features, How to reach it, Driving it, Gotchas in order,
  and at least one "Pass:" line
- every file in scripts/ is executable and is named in SKILL.md
- when SKILL_DIR is <repo>/.agents/skills/<name>, <repo>/.claude/skills/<name> is a symlink
  to it
EOF
}

[[ $# -eq 1 && "$1" != -h && "$1" != --help ]] || { usage; [[ $# -eq 1 ]] && exit 0; exit 2; }
dir="$(cd "$1" 2>/dev/null && pwd -P)" || { echo "No such directory: $1" >&2; exit 2; }
name="$(basename "$dir")"
problems=0
problem() { echo "[PROBLEM] $*"; problems=$((problems + 1)); }

skill_md="$dir/SKILL.md"
if [[ ! -f "$skill_md" ]]; then
  problem "missing SKILL.md"
else
  frontmatter="$(awk 'NR==1 && $0!="---"{exit} NR>1 && $0=="---"{exit} NR>1{print}' "$skill_md")"
  grep -qx "name: $name" <<<"$frontmatter" || problem "frontmatter name is not $name"
  grep -qE '^description: *[^ ]' <<<"$frontmatter" || problem "frontmatter has no description"
  for section in Launch Doctor Drive Evidence Cleanup Helpers "Human checks"; do
    grep -qx "## $section" "$skill_md" || problem "SKILL.md has no '## $section' section"
  done
fi

while IFS= read -r hit; do
  problem "unfilled marker: $hit"
done < <(grep -rn 'FILL:' "$dir" 2>/dev/null || true)

[[ -f "$dir/agents/openai.yaml" ]] || problem "missing agents/openai.yaml"

index="$dir/features/README.md"
if [[ ! -f "$index" ]]; then
  problem "missing features/README.md"
else
  while IFS= read -r target; do
    [[ -f "$dir/features/$target" ]] || problem "features/README.md links missing ./$target"
  done < <(grep -oE '\]\(\./[^)#]+\.md' "$index" | sed 's/^](\.\///')
  feature_count=0
  for feature in "$dir"/features/*.md; do
    [[ -f "$feature" && "$(basename "$feature")" != README.md ]] || continue
    feature_count=$((feature_count + 1))
    base="$(basename "$feature")"
    grep -qF "](./$base)" "$index" || problem "features/README.md does not link $base"
    order="$(grep -E '^## ' "$feature" | paste -sd'|' -)"
    [[ "$order" == "## Sub-features|## How to reach it|## Driving it|## Gotchas" ]] ||
      problem "$base H2 sections are '$order'"
    grep -qE '(^|[[:space:]])Pass:' "$feature" || problem "$base has no 'Pass:' criterion"
  done
  [[ "$feature_count" -gt 0 ]] || problem "features/ has no feature files"
fi

if [[ -d "$dir/scripts" ]]; then
  for helper in "$dir"/scripts/*; do
    [[ -f "$helper" ]] || continue
    [[ -x "$helper" ]] || problem "scripts/$(basename "$helper") is not executable"
    if [[ -f "$skill_md" ]] && ! grep -qF "$(basename "$helper")" "$skill_md"; then
      problem "scripts/$(basename "$helper") is not named in SKILL.md"
    fi
  done
fi

parent="$(dirname "$dir")"
if [[ "$(basename "$parent")" == skills && "$(basename "$(dirname "$parent")")" == .agents ]]; then
  link="$(dirname "$(dirname "$parent")")/.claude/skills/$name"
  if [[ ! -L "$link" ]]; then
    problem "missing symlink $link (Claude Code reads only .claude/skills)"
  elif [[ "$(cd "$link" 2>/dev/null && pwd -P)" != "$dir" ]]; then
    problem "$link does not resolve to $dir"
  fi
fi

if [[ "$problems" -gt 0 ]]; then
  echo "$problems problem(s) in $dir" >&2
  exit 1
fi
echo "[OK] $dir"
