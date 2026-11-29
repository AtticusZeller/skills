#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: check-verify-skill.sh SKILL_DIR

Check the structure of a generated verify-<repo> skill. It prints every problem it finds and
exits 1 if there are any:

- SKILL.md frontmatter is closed by ---, parses as YAML, names the directory (at most 64
  characters) and has a description (needs uv; PyYAML is resolved by uv)
- the sections Launch, Doctor, Drive, Evidence, Cleanup, Helpers, Human checks exist
- no FILL: marker is left anywhere in the skill
- agents/openai.yaml exists
- features/README.md links every feature file, and every link resolves
- each feature file has the H2s Sub-features, How to reach it, Driving it, Gotchas in order,
  and every "- **Label.**" step under Driving it has a backticked command and a non-empty
  "Pass:"; a feature file without H2 sections is reported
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

# Prints one problem per line for SKILL.md frontmatter: argv is the file and the expected name.
frontmatter_check='
import sys, yaml
path, expected = sys.argv[1], sys.argv[2]
lines = open(path, encoding="utf-8").read().split("\n")
if lines[0] != "---":
    sys.exit(print("SKILL.md does not start with a --- frontmatter line"))
if "---" not in lines[1:]:
    sys.exit(print("SKILL.md frontmatter has no closing --- line"))
try:
    data = yaml.safe_load("\n".join(lines[1 : lines.index("---", 1)]))
except yaml.YAMLError as error:
    sys.exit(print("SKILL.md frontmatter is not valid YAML: " + " ".join(str(error).split())))
if not isinstance(data, dict):
    sys.exit(print("SKILL.md frontmatter is not a mapping"))
name, description = data.get("name"), data.get("description")
if name != expected:
    print(f"frontmatter name is {name!r}, expected {expected!r}")
if len(expected) > 64:
    print(f"skill name {expected} is {len(expected)} characters; the limit is 64")
if not isinstance(description, str) or not description.strip():
    print("frontmatter has no description")
'

# KEEP: an awk program in single quotes; its $ fields are awk's, not the shell's.
# shellcheck disable=SC2016
# Prints one problem per line for the items under "## Driving it". Every list item there must
# be a step: a bullet starting "- **", with a backticked command before its Pass: line, and an
# indented continuation line that starts with a non-empty "Pass:".
driving_steps='
function report() {
  open = 0
  if (!pass_line) { print "step \"" label "\" has no continuation line starting with Pass:"; return }
  if (!cmd) print "step \"" label "\" has no backticked command before Pass:"
  if (empty) print "step \"" label "\" has an empty Pass:"
}
/^## / { if (open) report(); driving = ($0 == "## Driving it"); next }
!driving { next }
/^- \*\*/ { if (open) report(); label = substr($0, 1, 60); cmd = ($0 ~ /`[^`]+`/); pass_line = 0; empty = 0; open = 1; steps++; next }
/^([-*+]|[0-9]+[.)])[ \t]/ { if (open) report(); print "item \"" substr($0, 1, 60) "\" is not a step; steps start with - **Label.**"; next }
/^[ \t]*$/ { if (open) report(); next }
open && /^[ \t]+Pass:/ {
  if (!pass_line) { pass_line = 1; rest = $0; sub(/^[ \t]+Pass:/, "", rest); empty = (rest !~ /[^ \t]/) }
  next
}
open && /^[ \t]/ { if (!pass_line && $0 ~ /`[^`]+`/) cmd = 1; next }
open { report() }
END { if (open) report(); if (!steps) print "no steps (\"- **Label.**\" bullets) under ## Driving it" }
'

skill_md="$dir/SKILL.md"
if [[ ! -f "$skill_md" ]]; then
  problem "missing SKILL.md"
else
  parser_status=0
  parser_out="$(uv run --quiet --no-project --with pyyaml python -I -c "$frontmatter_check" "$skill_md" "$name" 2>&1)" ||
    parser_status=$?
  if [[ "$parser_status" -ne 0 ]]; then
    problem "frontmatter check could not run (exit $parser_status); SKILL.md frontmatter is unverified"
    while IFS= read -r hit; do problem "  $hit"; done <<<"$parser_out"
  elif [[ -n "$parser_out" ]]; then
    while IFS= read -r hit; do problem "$hit"; done <<<"$parser_out"
  fi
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
    order="$(grep -E '^## ' "$feature" | paste -sd'|' - || true)"
    if [[ -z "$order" ]]; then
      problem "$base has no H2 sections"
    elif [[ "$order" != "## Sub-features|## How to reach it|## Driving it|## Gotchas" ]]; then
      problem "$base H2 sections are '$order'"
    fi
    while IFS= read -r hit; do
      problem "$base: $hit"
    done < <(awk "$driving_steps" "$feature")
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
