#!/usr/bin/env bash
# Install global and skillset skills from manifests/skills.json.
# Supports full sync (default) or scoped sync (--skill / --changed).
set -euo pipefail

if [[ -s "$HOME/.nvm/nvm.sh" ]]; then
  # shellcheck disable=SC1091
  . "$HOME/.nvm/nvm.sh"
fi

usage() {
  cat <<'EOF'
Usage: install-skills.sh [--skill <name> ...] [--changed [--base <ref>]] [--dry-run] [--skip-context7-setup]

Without --skill or --changed, installs every scope "global" skill to
~/.agents/skills, ~/.claude/skills, and ~/.gemini/config/skills, installs each
scope "skillset" group to $SKILLSETS_DIR/<group> (default ~/skillsets), removes
relocated copies, and runs scripts/setup-context7.sh.

With --skill <name> (repeatable) and/or --changed, syncs only the selected
skills into their declared manifest scope and skips unrelated external sources,
relocated removals, and Context7 setup. Use --base <ref> with --changed to
include committed changes since <ref> in addition to uncommitted working-tree
changes under skills/.
EOF
}

dry_run=false
run_context7=true
changed_only=false
base_ref=""
selected_skills=()

while (($#)); do
  case "$1" in
    --skill)
      (($# >= 2)) || { echo "Missing value for --skill" >&2; usage >&2; exit 2; }
      selected_skills+=("$2")
      shift 2
      ;;
    --skill=*)
      [[ -n "${1#--skill=}" ]] || { echo "Missing value for --skill" >&2; usage >&2; exit 2; }
      selected_skills+=("${1#--skill=}")
      shift
      ;;
    --changed)
      changed_only=true
      shift
      ;;
    --base)
      (($# >= 2)) || { echo "Missing value for --base" >&2; usage >&2; exit 2; }
      base_ref="$2"
      shift 2
      ;;
    --base=*)
      [[ -n "${1#--base=}" ]] || { echo "Missing value for --base" >&2; usage >&2; exit 2; }
      base_ref="${1#--base=}"
      shift
      ;;
    --dry-run) dry_run=true; shift ;;
    --skip-context7-setup) run_context7=false; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown argument: $1" >&2; usage >&2; exit 2 ;;
  esac
done

if [[ -n "$base_ref" && "$changed_only" != true ]]; then
  echo "Error: --base requires --changed" >&2
  usage >&2
  exit 2
fi

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
manifest_cli=(node "$repo_root/scripts/skills-manifest.mjs")
skillsets_dir="${SKILLSETS_DIR:-$HOME/skillsets}"
agent_args=(-a codex -a claude-code -a pi -a antigravity)
allow_implicit_list="$("${manifest_cli[@]}" allow-implicit)"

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

enable_implicit_skills() {   # names (comma-separated) -> clear upstream manual-only switches on installed copies
  local names="$1" name root skill_file yaml_file
  local -a skill_names
  local -a global_roots=("$HOME/.agents/skills" "$HOME/.claude/skills" "$HOME/.gemini/config/skills")
  IFS=, read -r -a skill_names <<<"$names"
  for name in "${skill_names[@]}"; do
    grep -qxF "$name" <<<"$allow_implicit_list" || continue
    if [[ "$dry_run" == true ]]; then
      printf '+ enable-implicit %q\n' "$name"
      continue
    fi
    for root in "${global_roots[@]}"; do
      skill_file="$root/$name/SKILL.md"
      yaml_file="$root/$name/agents/openai.yaml"
      if [[ -f "$skill_file" ]]; then
        node -e 'const fs = require("fs"), p = process.argv[1];
          const raw = fs.readFileSync(p, "utf8");
          const next = raw.replace(/^---\n([\s\S]*?)\n---/, (m, fm) => {
            const cleaned = fm.split("\n").filter((l) => !/^disable-model-invocation:\s*true\s*$/.test(l)).join("\n");
            return `---\n${cleaned}\n---`;
          });
          if (next !== raw) fs.writeFileSync(p, next);' "$skill_file"
      fi
      if [[ -f "$yaml_file" ]]; then
        node -e 'const fs = require("fs"), p = process.argv[1];
          const raw = fs.readFileSync(p, "utf8");
          const next = raw.replace(/^(\s+allow_implicit_invocation:)\s*false\s*$/gm, "$1 true");
          if (next !== raw) fs.writeFileSync(p, next);' "$yaml_file"
      fi
    done
  done
}

lock_names() {   # skills-lock.json -> installed skill names
  node -e 'const l = JSON.parse(require("fs").readFileSync(process.argv[1], "utf8"));
    for (const n of Object.keys(l.skills ?? {})) console.log(n);' "$1"
}

collect_changed_skills() {
  local base="$1" path name
  git -C "$repo_root" rev-parse --git-dir >/dev/null 2>&1 || {
    echo "Error: --changed requires a git checkout" >&2
    exit 1
  }
  if [[ -n "$base" ]]; then
    git -C "$repo_root" rev-parse --verify "${base}^{commit}" >/dev/null 2>&1 || {
      echo "Error: invalid git base ref: $base" >&2
      exit 1
    }
  fi
  {
    if [[ -n "$base" ]]; then
      git -C "$repo_root" diff --name-only "$base...HEAD" -- skills/
    fi
    git -C "$repo_root" diff --name-only -- skills/
    git -C "$repo_root" diff --cached --name-only -- skills/
    git -C "$repo_root" ls-files --others --exclude-standard -- skills/
  } | while IFS= read -r path; do
    case "$path" in
      skills/*/*)
        name="${path#skills/}"
        name="${name%%/*}"
        [[ -d "$repo_root/skills/$name" ]] && printf '%s\n' "$name"
        ;;
    esac
  done | sort -u
}

if [[ "$changed_only" == true ]]; then
  changed_list="$(collect_changed_skills "$base_ref")"
  while IFS= read -r name; do
    [[ -n "$name" ]] || continue
    selected_skills+=("$name")
  done <<<"$changed_list"
fi

if [[ "$changed_only" == true || ${#selected_skills[@]} -gt 0 ]]; then
  if ((${#selected_skills[@]} == 0)); then
    printf '[INFO] No changed skills detected under skills/ (pass --skill <name> or --base <ref>)\n'
    exit 0
  fi
  resolved="$("${manifest_cli[@]}" resolve "${selected_skills[@]}")"
  while IFS=$'\t' read -r scope group source names; do
    [[ -n "$scope" ]] || continue
    add_args "$source" "$names"
    if [[ "$scope" == global ]]; then
      run_cmd npx -y skills add "${args[@]}" -g "${agent_args[@]}" -y
      enable_implicit_skills "$names"
    elif [[ "$scope" == skillset ]]; then
      run_in "$skillsets_dir/$group" npx -y skills add "${args[@]}" "${agent_args[@]}" -y
    fi
  done <<<"$resolved"
  exit 0
fi

while read -r name; do
  if [[ -e "$HOME/.agents/skills/$name" || -e "$HOME/.claude/skills/$name" || -e "$HOME/.gemini/config/skills/$name" ]]; then
    run_cmd npx -y skills remove "$name" -g -y
  fi
done < <("${manifest_cli[@]}" relocated)

while IFS=$'\t' read -r _ source names; do
  add_args "$source" "$names"
  run_cmd npx -y skills add "${args[@]}" -g "${agent_args[@]}" -y
  enable_implicit_skills "$names"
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
