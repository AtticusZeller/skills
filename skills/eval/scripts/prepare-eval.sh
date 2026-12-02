#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: prepare-eval.sh [options]

Create an isolated sandbox workspace outside the repository and mount candidate skills.

Options:
  --skill <dir>         Mount skill directory into <ws>/.agents/skills/<name> and
                        symlink <ws>/.claude/skills/<name> (repeatable)
  --slug <slug>         Short label for temp workspace name (default: run, or arm with --blind)
  --out-dir <dir>       Explicit workspace directory (must be outside any git repository)
  --copy-from <dir>     Copy fixture/project files into workspace (excluding .git)
  --git-init            Initialize a fresh git repo inside the workspace
  --prompt-file <path>  Prompt file to validate (checked for leak words with --blind)
  --blind               Enforce blind-eval hygiene: neutral temp prefix and reject leak
                        words in --slug, --out-dir, and --prompt-file (exit 2)
  -h, --help            Show this help message
EOF
}

LEAK_WORDS_REGEX='(^|[^a-z])(eval[a-z]*|test(s|ing)?|judg(e[sd]?|ing)|rubric[s]?|scor(e[sd]?|ing)|compar(e[sd]?|ing|ison)|benchmark[a-z]*|candidate[s]?|arena[s]?)([^a-z]|$)'

die_usage() {
  echo "Error: $*" >&2
  exit 2
}

resolve_abs_path() {
  local target="$1"
  if command -v python3 >/dev/null 2>&1; then
    python3 -c 'import os, sys; print(os.path.realpath(sys.argv[1]))' "$target"
    return
  fi
  if realpath -m "$target" 2>/dev/null; then
    return
  fi
  local suffix="" cur="$target" base parent
  [[ "$cur" == /* ]] || cur="$PWD/$cur"
  while [[ ! -e "$cur" ]]; do
    base="$(basename "$cur")"
    parent="$(dirname "$cur")"
    [[ "$parent" != "$cur" ]] || break
    suffix="/$base$suffix"
    cur="$parent"
  done
  if [[ -d "$cur" ]]; then
    cur="$(cd "$cur" && pwd -P)"
  else
    cur="$(cd "$(dirname "$cur")" && pwd -P)/$(basename "$cur")"
  fi
  printf '%s%s\n' "${cur%/}" "$suffix"
}

deepest_existing_dir() {
  local cur="$1"
  while [[ ! -d "$cur" ]]; do
    local parent
    parent="$(dirname "$cur")"
    [[ "$parent" != "$cur" ]] || break
    cur="$parent"
  done
  printf '%s\n' "$cur"
}

is_inside_dir() {
  local path="$1"
  local root="$2"
  [[ -n "$root" ]] || return 1
  [[ "$path" == "$root" || "$path" == "$root"/* ]]
}

check_no_leak_words() {
  local label="$1"
  local text="$2"
  local lower
  lower="$(printf '%s' "$text" | tr '[:upper:]' '[:lower:]')"
  if printf '%s\n' "$lower" | grep -Eq "$LEAK_WORDS_REGEX"; then
    die_usage "--blind rejected leak word in $label"
  fi
}

skill_dirs=()
slug=""
out_dir=""
copy_from=""
prompt_file=""
git_init=false
blind=false

while (($# > 0)); do
  case "$1" in
    --skill)
      (($# >= 2)) || die_usage "--skill requires a directory"
      skill_dirs+=("$2")
      shift 2
      ;;
    --slug)
      (($# >= 2)) || die_usage "--slug requires a value"
      slug="$2"
      shift 2
      ;;
    --out-dir)
      (($# >= 2)) || die_usage "--out-dir requires a directory"
      out_dir="$2"
      shift 2
      ;;
    --copy-from)
      (($# >= 2)) || die_usage "--copy-from requires a directory"
      copy_from="$2"
      shift 2
      ;;
    --prompt-file)
      (($# >= 2)) || die_usage "--prompt-file requires a file path"
      prompt_file="$2"
      shift 2
      ;;
    --git-init)
      git_init=true
      shift
      ;;
    --blind)
      blind=true
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      die_usage "unknown option: $1"
      ;;
  esac
done

if [[ -z "$slug" ]]; then
  if [[ "$blind" == true ]]; then
    slug="arm"
  else
    slug="run"
  fi
fi

if [[ ! "$slug" =~ ^[A-Za-z0-9._-]+$ || "$slug" == "." || "$slug" == ".." ]]; then
  die_usage "invalid --slug: $slug"
fi

if [[ -n "$prompt_file" && ! -f "$prompt_file" ]]; then
  die_usage "--prompt-file does not exist: $prompt_file"
fi

if [[ "$blind" == true ]]; then
  check_no_leak_words "--slug ($slug)" "$slug"
  if [[ -n "$out_dir" ]]; then
    check_no_leak_words "--out-dir ($out_dir)" "$out_dir"
  fi
  if [[ -n "$prompt_file" ]]; then
    check_no_leak_words "--prompt-file ($prompt_file)" "$(cat "$prompt_file")"
  fi
fi

if [[ -n "$copy_from" && ! -d "$copy_from" ]]; then
  die_usage "--copy-from directory does not exist: $copy_from"
fi

resolved_skills=()
skill_names=()
for raw_skill in "${skill_dirs[@]+"${skill_dirs[@]}"}"; do
  if [[ ! -d "$raw_skill" || ! -f "$raw_skill/SKILL.md" ]]; then
    die_usage "--skill directory must exist and contain SKILL.md: $raw_skill"
  fi
  abs_skill="$(resolve_abs_path "$raw_skill")"
  skill_name="$(basename "$abs_skill")"
  for seen_name in "${skill_names[@]+"${skill_names[@]}"}"; do
    if [[ "$seen_name" == "$skill_name" ]]; then
      die_usage "duplicate skill name: $skill_name"
    fi
  done
  resolved_skills+=("$abs_skill")
  skill_names+=("$skill_name")
done

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
script_repo_root="$(git -C "$script_dir" rev-parse --show-toplevel 2>/dev/null || true)"
[[ -z "$script_repo_root" ]] || script_repo_root="$(resolve_abs_path "$script_repo_root")"
cwd_repo_root="$(git rev-parse --show-toplevel 2>/dev/null || true)"
[[ -z "$cwd_repo_root" ]] || cwd_repo_root="$(resolve_abs_path "$cwd_repo_root")"

if [[ -n "$out_dir" ]]; then
  abs_out="$(resolve_abs_path "$out_dir")"
  if is_inside_dir "$abs_out" "$script_repo_root" || is_inside_dir "$abs_out" "$cwd_repo_root"; then
    die_usage "--out-dir must be outside the repository: $abs_out"
  fi
  ancestor="$(deepest_existing_dir "$abs_out")"
  if [[ -d "$ancestor" ]] && git -C "$ancestor" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    die_usage "--out-dir must be outside any git repository: $abs_out"
  fi
  if [[ -e "$abs_out" && ! -d "$abs_out" ]]; then
    die_usage "--out-dir exists and is not a directory: $abs_out"
  fi
  if [[ -d "$abs_out" ]] && [[ -n "$(ls -A "$abs_out")" ]]; then
    die_usage "--out-dir already exists and is not empty: $abs_out"
  fi
  mkdir -p "$abs_out"
  ws="$abs_out"
else
  prefix="skill-eval"
  if [[ "$blind" == true ]]; then
    prefix="ws"
  fi
  ws="$(mktemp -d "/tmp/${prefix}-${slug}-XXXXXX")"
fi

if [[ -n "$copy_from" ]]; then
  abs_copy="$(resolve_abs_path "$copy_from")"
  tar -C "$abs_copy" --exclude=.git -cf - . | tar -C "$ws" -xf -
fi

for idx in "${!resolved_skills[@]}"; do
  abs_skill="${resolved_skills[$idx]}"
  skill_name="${skill_names[$idx]}"
  mkdir -p "$ws/.agents/skills/$skill_name" "$ws/.claude/skills"
  tar -C "$abs_skill" --exclude=.git -cf - . | tar -C "$ws/.agents/skills/$skill_name" -xf -
  ln -s "../../.agents/skills/$skill_name" "$ws/.claude/skills/$skill_name"
done

if [[ "$git_init" == true ]]; then
  git -C "$ws" init -q
  mkdir -p "$ws/.git/info"
  printf '%s\n' ".agents/" ".claude/" >>"$ws/.git/info/exclude"
  if [[ -n "$(git -C "$ws" status --porcelain)" ]]; then
    git -C "$ws" add -A
    git -C "$ws" -c user.name="Workspace User" -c user.email="user@example.invalid" \
      commit -q -m "Initial commit"
  fi
fi

mounted_csv=""
if ((${#skill_names[@]} > 0)); then
  IFS=,
  mounted_csv="${skill_names[*]}"
  unset IFS
fi

printf 'workspace=%s\n' "$ws"
printf 'mounted_skills=%s\n' "$mounted_csv"
