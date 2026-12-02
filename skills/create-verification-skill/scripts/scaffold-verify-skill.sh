#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: scaffold-verify-skill.sh --repo DIR --name NAME

Create the skeleton of a repository's verification skill verify-NAME:

  DIR/.agents/skills/verify-NAME/SKILL.md            (Codex, Pi and Antigravity read .agents/skills)
  DIR/.agents/skills/verify-NAME/agents/openai.yaml
  DIR/.agents/skills/verify-NAME/features/README.md
  DIR/.claude/skills/verify-NAME -> ../../.agents/skills/verify-NAME   (Claude Code)

Files that already exist are kept unchanged, so the script is safe to rerun. It fails if
DIR/.claude/skills/verify-NAME exists and is not that symlink, if any destination resolves
outside DIR, or if verify-NAME exceeds 64 characters. Fill every FILL: marker, then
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
# Skill names are limited to 64 characters, and the verify- prefix counts.
(( ${#name} <= 57 )) || { echo "verify-$name is ${#name}+7 characters; skill names allow at most 64" >&2; exit 2; }
[[ "$repo" != *[[:cntrl:]]* ]] || { printf 'Repository path contains a control character: %q\n' "$repo" >&2; exit 2; }
[[ -d "$repo" ]] || { echo "No such directory: $repo" >&2; exit 2; }

# KEEP: $(pwd -P) drops trailing newlines, so a sibling "name<newline>" could pass for "name";
# the x sentinel keeps the path exact, and any control character is refused.
physical() {   # directory -> exact physical path
  local out
  out="$(cd "$1" && pwd -P && printf x)" || return 1
  out="${out%x}"
  out="${out%$'\n'}"
  [[ "$out" != *[[:cntrl:]]* ]] || { printf 'Path contains a control character: %q\n' "$out" >&2; return 1; }
  printf '%s' "$out"
}

assets="$(cd "$(dirname "${BASH_SOURCE[0]}")/../assets" && pwd)"
repo_real="$(physical "$repo")" || exit 1
skill="verify-$name"
dest="$repo/.agents/skills/$skill"
link="$repo/.claude/skills/$skill"
link_target="../../.agents/skills/$skill"

resolve() {   # path -> physical path; components that do not exist yet are appended as written
  local path="$1" rest="" base
  while [[ ! -e "$path" ]]; do
    if [[ -L "$path" ]]; then echo "Dangling symlink: $path" >&2; return 1; fi
    rest="/$(basename "$path")$rest"
    path="$(dirname "$path")"
  done
  if [[ -d "$path" ]]; then
    base="$(physical "$path")" || return 1
    printf '%s%s\n' "$base" "$rest"
  else
    base="$(physical "$(dirname "$path")")" || return 1
    printf '%s/%s%s\n' "$base" "$(basename "$path")" "$rest"
  fi
}

# Every check runs before the first write, so a refused layout leaves the filesystem untouched.
for path in "$dest" "$dest/agents" "$dest/features" "$(dirname "$link")"; do
  real="$(resolve "$path")" || exit 1
  [[ "$real" == "$repo_real/"* ]] || { echo "$path resolves to $real, outside $repo_real" >&2; exit 1; }
done
for file in SKILL.md agents/openai.yaml features/README.md; do
  [[ ! -L "$dest/$file" ]] || { echo "$dest/$file is a symlink; refusing to write through it" >&2; exit 1; }
done
dest_real="$(resolve "$dest")"
link_parent_real="$(resolve "$(dirname "$link")")"
link_resolves_to="$(resolve "$(dirname "$(dirname "$link_parent_real")")/.agents/skills/$skill")" || exit 1
[[ "$link_resolves_to" == "$dest_real" ]] ||
  { echo "$link -> $link_target would resolve to $link_resolves_to, not $dest_real" >&2; exit 1; }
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
[[ "$(cd "$link" 2>/dev/null && pwd -P)" == "$(cd "$dest" && pwd -P)" ]] ||
  { echo "$link does not resolve to $dest" >&2; exit 1; }
