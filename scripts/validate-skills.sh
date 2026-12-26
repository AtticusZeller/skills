#!/usr/bin/env bash
set -euo pipefail

if [[ -s "$HOME/.nvm/nvm.sh" ]]; then
  # shellcheck disable=SC1091
  . "$HOME/.nvm/nvm.sh"
fi

usage() {
  cat <<'EOF'
Usage: validate-skills.sh [--skill <name> ...] [--changed [--base <ref>]]

Without --skill or --changed, runs full repository validation: docs checks,
manifest check, frontmatter validation and per-skill regression tests for every
skill under skills/, repo script tests, discovery listing, and dry-run checks.

With --skill <name> (repeatable) and/or --changed, runs docs and manifest checks
plus validation and regression tests only for the selected/changed skills. When
--changed detects edits under scripts/ or manifests/, repo script tests also run.
EOF
}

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
bash "$repo_root/skills/repo-docs/scripts/check-docs.sh" "$repo_root/docs" --readme "$repo_root/README.md" --agents "$repo_root/AGENTS.md"
bash "$repo_root/skills/repo-docs/scripts/check-docs.sh" --agents-only "$repo_root/skills/bootstrap-dev-machine/assets/agents/common.md"

codex_root="${CODEX_HOME:-$HOME/.codex}"
validator="$codex_root/skills/.system/skill-creator/scripts/quick_validate.py"

if [[ ! -f "$validator" ]]; then
  echo "Missing validator: $validator" >&2
  exit 1
fi

tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT

node "$repo_root/scripts/skills-manifest.mjs" check "$repo_root"

scoped=false
run_repo_tests=true
run_discovery=true
target_skill_dirs=()

append_unique_dir() {
  local candidate="$1" existing
  if ((${#target_skill_dirs[@]} > 0)); then
    for existing in "${target_skill_dirs[@]}"; do
      [[ "$existing" == "$candidate" ]] && return 0
    done
  fi
  target_skill_dirs+=("$candidate")
}

if [[ "$changed_only" == true || ${#selected_skills[@]} -gt 0 ]]; then
  scoped=true
  run_repo_tests=false
  run_discovery=false

  if ((${#selected_skills[@]} > 0)); then
    for name in "${selected_skills[@]}"; do
      if [[ ! -d "$repo_root/skills/$name" ]]; then
        echo "Unknown personal skill directory: skills/$name" >&2
        exit 2
      fi
      append_unique_dir "$repo_root/skills/$name"
    done
  fi

  if [[ "$changed_only" == true ]]; then
    git -C "$repo_root" rev-parse --git-dir >/dev/null 2>&1 || {
      echo "Error: --changed requires a git checkout" >&2
      exit 1
    }
    if [[ -n "$base_ref" ]]; then
      git -C "$repo_root" rev-parse --verify "${base_ref}^{commit}" >/dev/null 2>&1 || {
        echo "Error: invalid git base ref: $base_ref" >&2
        exit 1
      }
    fi
    changed_paths="$(
      {
        if [[ -n "$base_ref" ]]; then
          git -C "$repo_root" diff --name-only "$base_ref...HEAD"
        fi
        git -C "$repo_root" diff --name-only
        git -C "$repo_root" diff --cached --name-only
        git -C "$repo_root" ls-files --others --exclude-standard
      } | sort -u
    )"
    while IFS= read -r path; do
      [[ -n "$path" ]] || continue
      case "$path" in
        skills/*/*)
          name="${path#skills/}"
          name="${name%%/*}"
          if [[ -d "$repo_root/skills/$name" ]]; then
            append_unique_dir "$repo_root/skills/$name"
          fi
          ;;
        scripts/*|manifests/*)
          run_repo_tests=true
          ;;
      esac
    done <<<"$changed_paths"
  fi
else
  for skill_dir in "$repo_root"/skills/*; do
    [[ -d "$skill_dir" ]] || continue
    target_skill_dirs+=("$skill_dir")
  done
fi

if ((${#target_skill_dirs[@]} > 0)); then
  check_dirs=()
  for skill_dir in "${target_skill_dirs[@]}"; do
    # KEEP: quick_validate rejects disable-model-invocation, which Claude Code and Pi read
    # for manual-only skills; validate a copy without that line.
    check_dir="$skill_dir"
    if grep -qx 'disable-model-invocation: true' "$skill_dir/SKILL.md"; then
      check_dir="$tmp_dir/$(basename "$skill_dir")"
      cp -r "$skill_dir" "$check_dir"
      sed -i.bak '/^disable-model-invocation: true$/d' "$check_dir/SKILL.md"
      rm -f "$check_dir/SKILL.md.bak"
    fi
    check_dirs+=("$check_dir")
  done

  env -u UV_DEFAULT_INDEX -u PIP_INDEX_URL \
    uv run --with pyyaml --default-index https://pypi.org/simple \
    python - "$validator" "${check_dirs[@]}" <<'PY'
import importlib.util
import pathlib
import sys

validator_path = sys.argv[1]
spec = importlib.util.spec_from_file_location("quick_validate", validator_path)
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)

failed = False
for raw_dir in sys.argv[2:]:
    skill_name = pathlib.Path(raw_dir).name
    valid, message = mod.validate_skill(raw_dir)
    if not valid:
        print(f"[FAIL] {skill_name}: {message}", file=sys.stderr)
        failed = True
    else:
        print(f"[PASS] {skill_name}: {message}")

sys.exit(1 if failed else 0)
PY

  for skill_dir in "${target_skill_dirs[@]}"; do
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
elif [[ "$scoped" == true && "$run_repo_tests" != true ]]; then
  printf '[INFO] Scoped validation checked docs and manifest only (no changed skills or scripts detected)\n'
fi

if [[ "$run_repo_tests" == true ]]; then
  bash "$repo_root/scripts/test-skills-manifest.sh"
  bash "$repo_root/scripts/test-install-skills.sh"
  if [[ -f "$repo_root/scripts/test-validate-skills.sh" ]]; then
    bash "$repo_root/scripts/test-validate-skills.sh"
  fi
fi

if [[ "$run_discovery" == true ]]; then
  npx -y skills add "$repo_root" --list --full-depth
fi

if [[ "$run_repo_tests" == true ]]; then
  bash "$repo_root/scripts/install-skills.sh" --dry-run
  bash "$repo_root/scripts/install-bundle.sh" --list
fi
