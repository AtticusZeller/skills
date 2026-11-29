#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: scaffold-verify-skill.sh --repo DIR --name NAME

Create the skeleton of a repository's verification skill verify-NAME:

  DIR/.agents/skills/verify-NAME/SKILL.md            (Codex and Pi read .agents/skills)
  DIR/.agents/skills/verify-NAME/agents/openai.yaml
  DIR/.agents/skills/verify-NAME/features/README.md
  DIR/.claude/skills/verify-NAME -> ../../.agents/skills/verify-NAME   (Claude Code)

Files that already exist are kept unchanged, so the script is safe to rerun. It fails if
DIR/.claude/skills/verify-NAME exists and is not that symlink. Fill every FILL: marker, then
run check-verify-skill.sh.
EOF
}

repo=""
name=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --repo) repo="${2:?--repo needs a value}"; shift 2 ;;
    --name) name="${2:?--name needs a value}"; shift 2 ;;
    -h | --help) usage; exit 0 ;;
    *) echo "Unknown argument: $1" >&2; usage >&2; exit 2 ;;
  esac
done
[[ -n "$repo" && -n "$name" ]] || { usage >&2; exit 2; }
[[ "$name" =~ ^[a-z0-9]+(-[a-z0-9]+)*$ ]] || { echo "NAME must be lowercase letters, digits and single hyphens: $name" >&2; exit 2; }
[[ -d "$repo" ]] || { echo "No such directory: $repo" >&2; exit 2; }

assets="$(cd "$(dirname "${BASH_SOURCE[0]}")/../assets" && pwd)"
skill="verify-$name"
dest="$repo/.agents/skills/$skill"
link="$repo/.claude/skills/$skill"
link_target="../../.agents/skills/$skill"

if [[ -L "$link" ]]; then
  [[ "$(readlink "$link")" == "$link_target" ]] || { echo "$link points to $(readlink "$link"), expected $link_target" >&2; exit 1; }
elif [[ -e "$link" ]]; then
  echo "$link exists and is not a symlink to $link_target; move it into $dest first" >&2
  exit 1
fi

render() {   # template destination
  local template="$1" target="$2"
  if [[ -e "$target" ]]; then
    echo "kept     $target"
    return
  fi
  mkdir -p "$(dirname "$target")"
  sed "s/{{REPO}}/$name/g" "$assets/$template" >"$target"
  echo "created  $target"
}

render SKILL.template.md "$dest/SKILL.md"
render openai.template.yaml "$dest/agents/openai.yaml"
render features-README.template.md "$dest/features/README.md"

if [[ -L "$link" ]]; then
  echo "kept     $link"
else
  mkdir -p "$(dirname "$link")"
  ln -s "$link_target" "$link"
  echo "created  $link -> $link_target"
fi
