#!/usr/bin/env bash
set -euo pipefail

if [[ -s "$HOME/.nvm/nvm.sh" ]]; then
  # shellcheck disable=SC1091
  . "$HOME/.nvm/nvm.sh"
fi

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
codex_root="${CODEX_HOME:-$HOME/.codex}"
validator="$codex_root/skills/.system/skill-creator/scripts/quick_validate.py"

if [[ ! -f "$validator" ]]; then
  echo "Missing validator: $validator" >&2
  exit 1
fi

tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT

node "$repo_root/scripts/skills-manifest.mjs" check "$repo_root"

for skill_dir in "$repo_root"/skills/*; do
  [[ -d "$skill_dir" ]] || continue
  # KEEP: quick_validate rejects disable-model-invocation, which Claude Code and Pi read
  # for manual-only skills; validate a copy without that line.
  check_dir="$skill_dir"
  if grep -qx 'disable-model-invocation: true' "$skill_dir/SKILL.md"; then
    check_dir="$tmp_dir/$(basename "$skill_dir")"
    cp -r "$skill_dir" "$check_dir"
    sed -i.bak '/^disable-model-invocation: true$/d' "$check_dir/SKILL.md"
    rm -f "$check_dir/SKILL.md.bak"
  fi
  # PYTHONUTF8 keeps Windows from decoding SKILL.md with the ANSI code page.
  env -u UV_DEFAULT_INDEX -u PIP_INDEX_URL PYTHONUTF8=1 \
    uv run --with pyyaml --default-index https://pypi.org/simple \
    python "$validator" "$check_dir"

  requires_script=false
  if compgen -G "$skill_dir/references/*.template.*" >/dev/null ||
    compgen -G "$skill_dir/assets/*" >/dev/null; then
    requires_script=true
  fi
  if [[ "$requires_script" == true ]]; then
    executable_found=false
    for helper in "$skill_dir"/scripts/*; do
      if [[ -f "$helper" && -x "$helper" ]]; then
        executable_found=true
        break
      fi
    done
    if [[ "$executable_found" != true ]]; then
      echo "Skill has fixed templates/assets but no executable helper: $skill_dir" >&2
      exit 1
    fi
  fi

  regression_found=false
  for test_script in "$skill_dir"/scripts/test-*.sh; do
    [[ -f "$test_script" ]] || continue
    regression_found=true
    bash "$test_script"
  done
  if [[ "$requires_script" == true && "$regression_found" != true ]]; then
    echo "Skill has fixed templates/assets but no regression test: $skill_dir" >&2
    exit 1
  fi
done

# This repository consumes its own skills-repo bundle through links, not copies.
while read -r name; do
  for agent_dir in .agents .claude; do
    link="$repo_root/$agent_dir/skills/$name"
    [[ -L "$link" && -f "$link/SKILL.md" ]] || { echo "Missing skills-repo bundle link: $link" >&2; exit 1; }
  done
done < <(node "$repo_root/scripts/skills-manifest.mjs" members skills-repo)

bash "$repo_root/scripts/test-install-skills.sh"
npx skills add "$repo_root" --list --full-depth
bash "$repo_root/scripts/install-skills.sh" --dry-run
bash "$repo_root/scripts/install-bundle.sh" --list
