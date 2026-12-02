#!/usr/bin/env bash
# Print repo-docs templates or install the starter docs/.docs-allowlist idempotently.
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: init-docs-check.sh --print <allowlist|pre-commit|github-actions|spec|experiments|agents>
       init-docs-check.sh --install-allowlist <DOCS_DIR> [--force]

Deterministic template helper for the repo-docs skill.

Actions:
  --print NAME                 Print the exact asset template to stdout:
                                 allowlist       assets/docs-allowlist.template
                                 pre-commit      assets/pre-commit-hook.template.yaml
                                 github-actions  assets/github-actions.template.yml
                                 spec            assets/spec.template.md
                                 experiments     assets/experiments.template.md
                                 agents          assets/AGENTS.template.md
  --install-allowlist DOCS_DIR Write DOCS_DIR/.docs-allowlist from the starter
                               template. Idempotent: keeps an existing file
                               untouched unless --force is passed.
  --force                      Overwrite an existing DOCS_DIR/.docs-allowlist.
  -h, --help                   Show this help text.

Exit status: 0 success, 2 usage or setup error.
EOF
}

die() {
  printf 'init-docs-check: %s\n' "$1" >&2
  exit 2
}

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
assets_dir="${script_dir}/../assets"

template_path() {
  case $1 in
    allowlist) printf '%s/docs-allowlist.template' "$assets_dir" ;;
    pre-commit) printf '%s/pre-commit-hook.template.yaml' "$assets_dir" ;;
    github-actions) printf '%s/github-actions.template.yml' "$assets_dir" ;;
    spec) printf '%s/spec.template.md' "$assets_dir" ;;
    experiments) printf '%s/experiments.template.md' "$assets_dir" ;;
    agents) printf '%s/AGENTS.template.md' "$assets_dir" ;;
    *) return 1 ;;
  esac
}

is_known_flag() {
  case $1 in
    --print | --install-allowlist | --force | -h | --help) return 0 ;;
    *) return 1 ;;
  esac
}

action=''
print_name=''
install_dir=''
force=false

while (($#)); do
  case $1 in
    --print)
      (($# >= 2)) || die '--print requires a template name'
      ! is_known_flag "$2" || die '--print requires a template name'
      [[ -z $action ]] || die 'specify only one action (--print or --install-allowlist)'
      action='print'
      print_name=$2
      shift 2
      ;;
    --install-allowlist)
      (($# >= 2)) || die '--install-allowlist requires a DOCS_DIR'
      ! is_known_flag "$2" || die '--install-allowlist requires a DOCS_DIR'
      [[ -z $action ]] || die 'specify only one action (--print or --install-allowlist)'
      action='install-allowlist'
      install_dir=$2
      shift 2
      ;;
    --force)
      force=true
      shift
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    *)
      die "unknown option or argument: $1"
      ;;
  esac
done

[[ -n $action ]] || die 'missing action (run with --help for usage)'

if [[ $action == 'print' ]]; then
  [[ $force == false ]] || die '--force cannot be used with --print'
  tpl="$(template_path "$print_name")" ||
    die "unknown template: $print_name (expected: allowlist, pre-commit, github-actions, spec, experiments, agents)"
  [[ -f $tpl ]] || die "template file not found: $tpl"
  cat -- "$tpl"
  exit 0
fi

[[ -n $install_dir ]] || die 'DOCS_DIR must not be empty'
[[ $install_dir != *[[:cntrl:]]* ]] || die 'DOCS_DIR must not contain control characters'
while [[ $install_dir == */ && $install_dir != '/' ]]; do
  install_dir=${install_dir%/}
done
if [[ -e $install_dir && ! -d $install_dir ]]; then
  die "target path exists and is not a directory: $install_dir"
fi

tpl="$(template_path allowlist)"
[[ -f $tpl ]] || die "template file not found: $tpl"

mkdir -p -- "$install_dir"
if [[ $install_dir == '/' ]]; then
  target='/.docs-allowlist'
else
  target="${install_dir}/.docs-allowlist"
fi

if [[ -e $target || -L $target ]]; then
  if [[ $force != true ]]; then
    printf 'init-docs-check: kept existing %s (use --force to overwrite)\n' "$target"
    exit 0
  fi
  rm -f -- "$target"
  cp -- "$tpl" "$target"
  printf 'init-docs-check: overwrote %s\n' "$target"
  exit 0
fi

cp -- "$tpl" "$target"
printf 'init-docs-check: installed %s\n' "$target"
