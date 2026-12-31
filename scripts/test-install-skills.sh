#!/usr/bin/env bash
# Regression test for install-skills.sh and install-bundle.sh with a logging npx stub.
set -euo pipefail

if [[ -s "$HOME/.nvm/nvm.sh" ]]; then
  # shellcheck disable=SC1091
  . "$HOME/.nvm/nvm.sh"
fi

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT
fail() { printf '[FAIL] %s\n' "$*" >&2; exit 1; }

export SKILLS_MANIFEST="$tmp_dir/skills.json"
cat >"$SKILLS_MANIFEST" <<'EOF'
{
  "version": 2,
  "skillsets": { "tools": { "description": "t" } },
  "bundles": { "ml": { "description": "m" }, "own": { "description": "o" } },
  "skills": [
    { "name": "g1", "source": "personal", "scope": "global" },
    { "name": "g2", "source": "acme/skills", "scope": "global" },
    { "name": "g3", "source": "acme/skills", "scope": "global" },
    { "name": "t1", "source": "personal", "scope": "skillset", "group": "tools" },
    { "name": "b1", "source": "acme/ml", "scope": "bundle", "group": "ml" },
    { "name": "b2", "source": "personal", "scope": "bundle", "group": "own" },
    { "name": "ext", "source": "external-managed" }
  ]
}
EOF

export HOME="$tmp_dir/home"
export SKILLSETS_DIR="$tmp_dir/sets"
unset CODEX_HOME CLAUDE_CONFIG_DIR
mkdir -p "$HOME/.agents/skills/t1" "$HOME/.claude/skills/b1" "$HOME/.agents/skills/ext" \
  "$HOME/.agents/skills/g1" "$HOME/.gemini/config/skills/b2" "$SKILLSETS_DIR/tools"
printf '{"version":2,"skills":{"t1":{},"gone":{}}}\n' >"$SKILLSETS_DIR/tools/skills-lock.json"

mkdir -p "$tmp_dir/bin"
cat >"$tmp_dir/bin/npx" <<'EOF'
#!/usr/bin/env bash
printf '%s|%s\n' "$PWD" "$*" >>"$NPX_LOG"
if [[ "${2:-}" == ctx7 && -n "${CODEX_HOME:-}" ]]; then
  printf '\n<!-- context7 -->\nUse ctx7.\n<!-- context7 -->\n' >>"$CODEX_HOME/AGENTS.md"
fi
EOF
chmod +x "$tmp_dir/bin/npx"
export PATH="$tmp_dir/bin:$PATH" NPX_LOG="$tmp_dir/npx.log"

snapshot() { (cd "$tmp_dir" && find home sets -print | sort); }
before="$(snapshot)"
bash "$repo_root/scripts/install-skills.sh" --dry-run >"$tmp_dir/dry"
[[ ! -e "$NPX_LOG" && "$before" == "$(snapshot)" ]] || fail "dry run executed commands or changed files"
[[ "$(grep -cF 'npx -y skills ' "$tmp_dir/dry")" == 7 ]] || fail "dry run should preview seven noninteractive Skills CLI commands"
grep -qxF '+ npx -y skills remove b2 -g -y' "$tmp_dir/dry" || fail "dry run should preview removal of the Antigravity-only skill"
grep -qF '/scripts/setup-context7.sh' "$tmp_dir/dry" || fail "dry run should preview Context7 setup"

expected="$tmp_dir/expected"
printf '%s\n' \
  "$PWD|-y skills remove t1 -g -y" \
  "$PWD|-y skills remove b1 -g -y" \
  "$PWD|-y skills remove b2 -g -y" \
  "$PWD|-y skills add $repo_root --full-depth --skill g1 -g -a codex -a claude-code -a pi -a antigravity -y" \
  "$PWD|-y skills add acme/skills --skill g2 --skill g3 -g -a codex -a claude-code -a pi -a antigravity -y" \
  "$SKILLSETS_DIR/tools|-y skills remove gone -y" \
  "$SKILLSETS_DIR/tools|-y skills add $repo_root --full-depth --skill t1 -a codex -a claude-code -a pi -a antigravity -y" \
  >"$expected"
bash "$repo_root/scripts/install-skills.sh" --skip-context7-setup >/dev/null
diff -u "$expected" "$NPX_LOG" || fail "install-skills.sh commands"

: >"$NPX_LOG"
bash "$repo_root/scripts/install-skills.sh" --skill g1 --skill t1 --dry-run >"$tmp_dir/scoped-dry"
[[ ! -s "$NPX_LOG" ]] || fail "scoped dry run executed commands"
[[ "$(grep -cF 'npx -y skills ' "$tmp_dir/scoped-dry")" == 2 ]] || fail "scoped dry run should preview exactly two commands"
if grep -qF 'setup-context7.sh' "$tmp_dir/scoped-dry" || grep -qF 'acme/skills' "$tmp_dir/scoped-dry" || grep -qF 'skills remove' "$tmp_dir/scoped-dry"; then
  fail "scoped dry run must skip unrelated repos, removals, and Context7"
fi

bash "$repo_root/scripts/install-skills.sh" --skill g1 --skill t1 --skill g1 >/dev/null
printf '%s\n' \
  "$PWD|-y skills add $repo_root --full-depth --skill g1 -g -a codex -a claude-code -a pi -a antigravity -y" \
  "$SKILLSETS_DIR/tools|-y skills add $repo_root --full-depth --skill t1 -a codex -a claude-code -a pi -a antigravity -y" \
  >"$expected"
diff -u "$expected" "$NPX_LOG" || fail "scoped install-skills.sh commands"

if bash "$repo_root/scripts/install-skills.sh" --skill b1 2>/dev/null; then fail "bundle skill accepted by install-skills.sh --skill"; fi
if bash "$repo_root/scripts/install-skills.sh" --skill ext 2>/dev/null; then fail "external-managed skill accepted by install-skills.sh --skill"; fi
if bash "$repo_root/scripts/install-skills.sh" --skill nope 2>/dev/null; then fail "unknown skill accepted by install-skills.sh --skill"; fi
if bash "$repo_root/scripts/install-skills.sh" --base HEAD 2>/dev/null; then fail "--base without --changed accepted"; fi

git_repo="$tmp_dir/git-repo"
mkdir -p "$git_repo/scripts" "$git_repo/manifests" "$git_repo/skills/g1" "$git_repo/skills/t1"
cp "$repo_root/scripts/install-skills.sh" "$repo_root/scripts/skills-manifest.mjs" "$git_repo/scripts/"
cp "$SKILLS_MANIFEST" "$git_repo/manifests/skills.json"
printf -- '---\nname: g1\ndescription: d\n---\n' >"$git_repo/skills/g1/SKILL.md"
printf -- '---\nname: t1\ndescription: d\n---\n' >"$git_repo/skills/t1/SKILL.md"
git -C "$git_repo" init -q
git -C "$git_repo" config user.email "test@example.com"
git -C "$git_repo" config user.name "Test"
git -C "$git_repo" add -A
git -C "$git_repo" commit -q -m "init"

: >"$NPX_LOG"
SKILLS_MANIFEST="$git_repo/manifests/skills.json" bash "$git_repo/scripts/install-skills.sh" --changed >"$tmp_dir/changed-clean"
[[ ! -s "$NPX_LOG" ]] || fail "--changed on clean tree should not run npx"
grep -qF 'No changed skills detected' "$tmp_dir/changed-clean" || fail "--changed on clean tree missing info message"

printf 'edit\n' >>"$git_repo/skills/g1/SKILL.md"
SKILLS_MANIFEST="$git_repo/manifests/skills.json" bash "$git_repo/scripts/install-skills.sh" --changed >/dev/null
printf '%s\n' \
  "$PWD|-y skills add $git_repo --full-depth --skill g1 -g -a codex -a claude-code -a pi -a antigravity -y" \
  >"$expected"
diff -u "$expected" "$NPX_LOG" || fail "--changed should sync only modified skill g1"

git -C "$git_repo" add skills/g1/SKILL.md
git -C "$git_repo" commit -q -m "edit g1"
: >"$NPX_LOG"
SKILLS_MANIFEST="$git_repo/manifests/skills.json" bash "$git_repo/scripts/install-skills.sh" --changed --base HEAD~1 >/dev/null
diff -u "$expected" "$NPX_LOG" || fail "--changed --base HEAD~1 should sync committed skill g1"

: >"$NPX_LOG"
bash "$repo_root/scripts/install-bundle.sh" --target "$tmp_dir/proj" ml own >/dev/null
printf '%s\n' \
  "$tmp_dir/proj|-y skills add acme/ml --skill b1 -a codex -a claude-code -a pi -a antigravity -y" \
  "$tmp_dir/proj|-y skills add AtticusZeller/skills --full-depth --skill b2 -a codex -a claude-code -a pi -a antigravity -y" \
  >"$expected"
diff -u "$expected" "$NPX_LOG" || fail "install-bundle.sh commands"

out="$(cd "$tmp_dir/proj" && bash "$repo_root/scripts/install-bundle.sh" --dry-run ml)"
printf '%s\n' "$out" | grep -qF "(cd $tmp_dir/proj && npx -y skills add acme/ml" ||
  fail "bundle dry run should preview a noninteractive install in the current directory"
out="$(bash "$repo_root/scripts/install-bundle.sh" --target "$tmp_dir/preview" --dry-run ml)"
printf '%s\n' "$out" | grep -qF "(cd $tmp_dir/preview && npx -y skills add acme/ml" ||
  fail "bundle dry run should preview a noninteractive install in the specified directory"
[[ ! -e "$tmp_dir/preview" ]] || fail "bundle dry run created the target"
diff -u "$expected" "$NPX_LOG" || fail "bundle dry run executed commands"
out="$(bash "$repo_root/scripts/install-bundle.sh" --list)"
grep -q '^ml  *b1 ' <<<"$out" || fail "bundle list"
if bash "$repo_root/scripts/install-bundle.sh" nope 2>/dev/null; then fail "unknown bundle accepted"; fi

: >"$NPX_LOG"
mkdir -p "$HOME/.codex" "$HOME/.claude/rules" "$HOME/.agents/skills/find-docs"
printf -- '---\nname: find-docs\ndescription: d\n---\n' >"$HOME/.agents/skills/find-docs/SKILL.md"
: >"$HOME/.claude/rules/context7.md"
printf '# Notes\n\n- keep\n\n<!-- context7 -->\nUse ctx7.\n\n## Steps\n<!-- context7 -->\n' >"$HOME/.codex/AGENTS.md"
before="$(cksum "$HOME/.codex/AGENTS.md" "$HOME/.claude/rules/context7.md")"
bash "$repo_root/scripts/setup-context7.sh" --dry-run >"$tmp_dir/ctx7-dry"
grep -qxF '+ npx -y ctx7 setup --cli --claude --codex -y' "$tmp_dir/ctx7-dry" ||
  fail "Context7 dry run should preview noninteractive setup"
grep -qxF "+ link $HOME/.gemini/config/skills/find-docs -> ../../../.agents/skills/find-docs when $HOME/.agents/skills/find-docs exists" "$tmp_dir/ctx7-dry" ||
  fail "Context7 dry run should preview Antigravity find-docs symlink"
[[ ! -s "$NPX_LOG" && ! -e "$HOME/.gemini/config/skills/find-docs" && ! -L "$HOME/.gemini/config/skills/find-docs" && "$before" == "$(cksum "$HOME/.codex/AGENTS.md" "$HOME/.claude/rules/context7.md")" ]] ||
  fail "Context7 dry run executed commands or changed files"
mkdir -p "$HOME/.gemini/config/skills"
ln -s "../../../.agents/skills/nonexistent" "$HOME/.gemini/config/skills/find-docs"
bash "$repo_root/scripts/setup-context7.sh" >/dev/null
bash "$repo_root/scripts/setup-context7.sh" >/dev/null
[[ "$(cat "$HOME/.codex/AGENTS.md")" == $'# Notes\n\n- keep' ]] || fail "setup-context7.sh should drop the Context7 block"
[[ ! -e "$HOME/.claude/rules/context7.md" ]] || fail "setup-context7.sh should remove the Claude rule"
[[ -L "$HOME/.gemini/config/skills/find-docs" && "$(readlink "$HOME/.gemini/config/skills/find-docs")" == "../../../.agents/skills/find-docs" && -f "$HOME/.gemini/config/skills/find-docs/SKILL.md" ]] ||
  fail "setup-context7.sh should link Antigravity find-docs to ../../../.agents/skills/find-docs"
printf '%s\n' "$PWD|-y ctx7 setup --cli --claude --codex -y" "$PWD|-y ctx7 setup --cli --claude --codex -y" >"$expected"
diff -u "$expected" "$NPX_LOG" || fail "setup-context7.sh commands"

fresh="$tmp_dir/fresh"
mkdir -p "$fresh/.codex"
CODEX_HOME="$fresh/.codex" bash "$repo_root/scripts/setup-context7.sh" >/dev/null
bash "$repo_root/skills/bootstrap-dev-machine/scripts/install-machine-handoff.sh" --target-home "$fresh" --platform linux >/dev/null
[[ -s "$fresh/.codex/AGENTS.md" ]] || fail "Context7 blocked shared instructions on first install"
: >"$fresh/.codex/AGENTS.md"
CODEX_HOME="$fresh/.codex" bash "$repo_root/scripts/setup-context7.sh" >/dev/null
[[ -f "$fresh/.codex/AGENTS.md" && ! -s "$fresh/.codex/AGENTS.md" ]] || fail "lost existing empty instructions"
printf '<!-- context7 -->\nUser content\n' >"$HOME/.codex/AGENTS.md"
if bash "$repo_root/scripts/setup-context7.sh" >/dev/null 2>&1; then fail "accepted incomplete Context7 block"; fi
grep -qxF 'User content' "$HOME/.codex/AGENTS.md" || fail "truncated instructions after unmatched marker"

printf '{"version":2,"skills":[{"name":"x","source":"personal","scope":"bundle","group":"none"}]}\n' >"$SKILLS_MANIFEST"
if node "$repo_root/scripts/skills-manifest.mjs" check "$repo_root" 2>/dev/null; then fail "undefined group accepted"; fi

cat >"$SKILLS_MANIFEST" <<'EOF'
{
  "version": 2,
  "skills": [
    { "name": "p1", "source": "acme/plugins", "scope": "global", "allow_implicit": true },
    { "name": "p2", "source": "acme/plugins", "scope": "global" },
    { "name": "p3", "source": "acme/plugins", "scope": "global", "allow_implicit": false },
    { "name": "p4", "source": "acme/plugins", "scope": "global", "allow_implicit": false }
  ]
}
EOF
rm -rf "$HOME/.agents/skills/p1" "$HOME/.claude/skills/p1" "$HOME/.gemini/config/skills/p1" "$HOME/.agents/skills/p2"
mkdir -p "$HOME/.agents/skills/p1/agents" "$HOME/.agents/skills/p2"
printf -- '---\nname: p1\ndescription: d\ndisable-model-invocation: true\n---\nbody\n' >"$HOME/.agents/skills/p1/SKILL.md"
printf 'policy:\n  allow_implicit_invocation: false\n' >"$HOME/.agents/skills/p1/agents/openai.yaml"
printf -- '---\nname: p2\ndescription: d\ndisable-model-invocation: true\n---\nbody\n' >"$HOME/.agents/skills/p2/SKILL.md"
ln -s "../../.agents/skills/p1" "$HOME/.claude/skills/p1"
ln -s "../../../.agents/skills/p1" "$HOME/.gemini/config/skills/p1"
bash "$repo_root/scripts/install-skills.sh" --skill p1 --skill p2 >/dev/null
if grep -q 'disable-model-invocation' "$HOME/.claude/skills/p1/SKILL.md"; then fail "allow_implicit left disable-model-invocation on p1"; fi
grep -q 'allow_implicit_invocation: true' "$HOME/.agents/skills/p1/agents/openai.yaml" || fail "allow_implicit did not flip openai.yaml"
grep -q 'disable-model-invocation: true' "$HOME/.agents/skills/p2/SKILL.md" || fail "non-allow_implicit skill p2 was modified"

manual="$HOME/.agents/skills/p3"
existing="$HOME/.agents/skills/p4"
mkdir -p "$manual" "$existing/agents"
printf -- '---\nname: p3\ndescription: d\n---\nbody\n' >"$manual/SKILL.md"
printf -- '---\nname: p4\ndescription: d\ndisable-model-invocation: false\n---\nbody\n' >"$existing/SKILL.md"
printf 'interface:\n  display_name: Keep\npolicy:\n  allow_implicit_invocation: true\n' >"$existing/agents/openai.yaml"
bash "$repo_root/scripts/install-skills.sh" --skill p3 --dry-run >/dev/null
[[ ! -e "$manual/agents" ]] || fail "dry run created Codex policy"
bash "$repo_root/scripts/install-skills.sh" --skill p3 >/dev/null
grep -qx 'disable-model-invocation: true' "$manual/SKILL.md" || fail "manual skill still auto-invocable"
grep -qx '  allow_implicit_invocation: false' "$manual/agents/openai.yaml" || fail "missing Codex policy"
grep -qx 'disable-model-invocation: false' "$existing/SKILL.md" || fail "modified unselected skill"
bash "$repo_root/scripts/install-skills.sh" --skip-context7-setup >/dev/null
for dir in "$manual" "$existing"; do
  [[ "$(grep -c '^disable-model-invocation:' "$dir/SKILL.md")" == 1 ]] || fail "duplicate manual flags"
  grep -qx 'disable-model-invocation: true' "$dir/SKILL.md" || fail "manual flag not set"
  [[ "$(grep -c '^policy:' "$dir/agents/openai.yaml")" == 1 ]] || fail "duplicate Codex policy"
  grep -qx '  allow_implicit_invocation: false' "$dir/agents/openai.yaml" || fail "Codex policy not set"
done
grep -qx '  display_name: Keep' "$existing/agents/openai.yaml" || fail "lost Codex metadata"


# Regression: malformed manifest fails fast in both --dry-run and --skip-context7-setup
bad_json="$tmp_dir/malformed.json"
printf '{not valid json\n' >"$bad_json"
for flag in --dry-run --skip-context7-setup; do
  if SKILLS_MANIFEST="$bad_json" bash "$repo_root/scripts/install-skills.sh" "$flag" >/dev/null 2>"$tmp_dir/bad.err"; then
    fail "malformed manifest must fail under $flag"
  fi
done

# Regression: invalid allow_implicit (personal source or non-boolean) fails before mutating installed files
for bad_entry in \
  '{"name":"p1","source":"personal","scope":"global","allow_implicit":false}' \
  '{"name":"p3","source":"acme/manual","scope":"global","allow_implicit":"false"}'; do
  bad_manifest="$tmp_dir/bad-allow.json"
  printf '{"version":2,"skillsets":{},"bundles":{},"skills":[%s]}\n' "$bad_entry" >"$bad_manifest"
  target_name="$(node -e 'console.log(JSON.parse(process.argv[1]).name)' "$bad_entry")"
  target_dir="$HOME/.agents/skills/$target_name"
  mkdir -p "$target_dir/agents"
  printf -- '---\nname: %s\n---\nbody\n' "$target_name" >"$target_dir/SKILL.md"
  printf 'policy:\n  allow_implicit_invocation: true\n' >"$target_dir/agents/openai.yaml"
  before_md="$(cat "$target_dir/SKILL.md")"
  before_yaml="$(cat "$target_dir/agents/openai.yaml")"
  if SKILLS_MANIFEST="$bad_manifest" bash "$repo_root/scripts/install-skills.sh" --skill "$target_name" >/dev/null 2>"$tmp_dir/bad-allow.err"; then
    fail "invalid allow_implicit entry must fail installer: $bad_entry"
  fi
  [[ "$(cat "$target_dir/SKILL.md")" == "$before_md" ]] || fail "invalid allow_implicit mutated SKILL.md"
  [[ "$(cat "$target_dir/agents/openai.yaml")" == "$before_yaml" ]] || fail "invalid allow_implicit mutated openai.yaml"
done

# Regression: YAML block scalar literal preserved and inline policy updated in-place without duplicate policy key
literal_dir="$HOME/.agents/skills/p3"
mkdir -p "$literal_dir/agents"
printf -- '---\nname: p3\ndescription: test\n---\nbody\n' >"$literal_dir/SKILL.md"
cat >"$literal_dir/agents/openai.yaml" <<'EOF'
interface:
  default_prompt: |
    allow_implicit_invocation: true
policy:
  allow_implicit_invocation: true
EOF
bash "$repo_root/scripts/install-skills.sh" --skill p3 >/dev/null
grep -qx '    allow_implicit_invocation: true' "$literal_dir/agents/openai.yaml" || fail "mutated block scalar literal"
grep -qx '  allow_implicit_invocation: false' "$literal_dir/agents/openai.yaml" || fail "did not update real policy key"

printf 'policy: {allow_implicit_invocation: true}\n' >"$literal_dir/agents/openai.yaml"
bash "$repo_root/scripts/install-skills.sh" --skill p3 >/dev/null
[[ "$(grep -c '^policy:' "$literal_dir/agents/openai.yaml")" == 1 ]] || fail "duplicate policy key on inline map"
grep -qx 'policy: {allow_implicit_invocation: false}' "$literal_dir/agents/openai.yaml" || fail "inline policy map not updated in-place"


# Regression: full install fails before any global remove/add when a skillset skill has invalid allow_implicit
moved_manifest="$tmp_dir/moved-allow.json"
cat >"$moved_manifest" <<'EOF'
{
  "version": 2,
  "skillsets": { "tools": { "description": "Tools" } },
  "bundles": { "ml": { "description": "ML" } },
  "skills": [
    { "name": "p3", "source": "acme/manual", "scope": "global", "allow_implicit": false },
    { "name": "moved-bad", "source": "acme/manual", "scope": "skillset", "group": "tools", "allow_implicit": false },
    { "name": "b1", "source": "acme/ml", "scope": "bundle", "group": "ml", "allow_implicit": false }
  ]
}
EOF
mkdir -p "$HOME/.agents/skills/moved-bad" "$HOME/.agents/skills/p3/agents"
printf 'policy:\n  allow_implicit_invocation: true\n' >"$HOME/.agents/skills/p3/agents/openai.yaml"
before_moved_yaml="$(cat "$HOME/.agents/skills/p3/agents/openai.yaml")"
: >"$NPX_LOG"
if SKILLS_MANIFEST="$moved_manifest" bash "$repo_root/scripts/install-skills.sh" --skip-context7-setup >/dev/null 2>"$tmp_dir/moved.err"; then
  fail "full install must fail when skillset skill has invalid allow_implicit"
fi
[[ ! -s "$NPX_LOG" ]] || fail "full install invoked npx before rejecting invalid skillset allow_implicit: $(cat "$NPX_LOG")"
[[ "$(cat "$HOME/.agents/skills/p3/agents/openai.yaml")" == "$before_moved_yaml" ]] || fail "full install mutated p3 before failing"

# Regression: batch apply-invocation validates whole batch before writing any skill
batch_manifest="$tmp_dir/batch-allow.json"
cat >"$batch_manifest" <<'EOF'
{
  "version": 2,
  "skillsets": {},
  "bundles": {},
  "skills": [
    { "name": "p3", "source": "acme/manual", "scope": "global", "allow_implicit": false },
    { "name": "p4", "source": "acme/manual", "scope": "global", "allow_implicit": "false" }
  ]
}
EOF
if SKILLS_MANIFEST="$batch_manifest" node "$repo_root/scripts/skills-manifest.mjs" apply-invocation "p3,p4" false >/dev/null 2>"$tmp_dir/batch.err"; then
  fail "batch apply-invocation must fail when any selected skill has invalid allow_implicit"
fi
[[ "$(cat "$HOME/.agents/skills/p3/agents/openai.yaml")" == "$before_moved_yaml" ]] || fail "batch apply-invocation partially mutated p3"

# Regression: install-bundle.sh propagates installs bundle validation failure in both --dry-run and real mode
for bflag in --dry-run ""; do
  : >"$NPX_LOG"
  if [[ -n "$bflag" ]]; then
    if SKILLS_MANIFEST="$moved_manifest" bash "$repo_root/scripts/install-bundle.sh" "$bflag" --target "$tmp_dir/bad-bundle" ml >/dev/null 2>"$tmp_dir/bundle.err"; then
      fail "install-bundle.sh --dry-run must fail on invalid bundle allow_implicit"
    fi
  else
    if SKILLS_MANIFEST="$moved_manifest" bash "$repo_root/scripts/install-bundle.sh" --target "$tmp_dir/bad-bundle" ml >/dev/null 2>"$tmp_dir/bundle.err"; then
      fail "install-bundle.sh must fail on invalid bundle allow_implicit"
    fi
  fi
  [[ ! -s "$NPX_LOG" ]] || fail "install-bundle.sh invoked npx on invalid bundle allow_implicit"
done

# Regression: quoted YAML keys in inline/block policy maps update in-place for both false and true
q_dir="$HOME/.agents/skills/p3"
mkdir -p "$q_dir/agents"
printf -- '---\nname: p3\ndescription: test\n---\nbody\n' >"$q_dir/SKILL.md"
printf 'policy: {"allow_implicit_invocation": true}\n' >"$q_dir/agents/openai.yaml"
bash "$repo_root/scripts/install-skills.sh" --skill p3 >/dev/null
grep -qx 'policy: {"allow_implicit_invocation": false}' "$q_dir/agents/openai.yaml" || fail "quoted flow key not updated to false"
printf '"policy": {"allow_implicit_invocation": true} # keep\n' >"$q_dir/agents/openai.yaml"
bash "$repo_root/scripts/install-skills.sh" --skill p3 >/dev/null
grep -qx '"policy": {"allow_implicit_invocation": false} # keep' "$q_dir/agents/openai.yaml" || fail "quoted top-level policy key not preserved/updated"
q_true_manifest="$tmp_dir/q-true.json"
printf '{"version":2,"skillsets":{},"bundles":{},"skills":[{"name":"p3","source":"acme/manual","scope":"global","allow_implicit":true}]}\n' >"$q_true_manifest"
SKILLS_MANIFEST="$q_true_manifest" bash "$repo_root/scripts/install-skills.sh" --skill p3 >/dev/null
grep -qx '"policy": {"allow_implicit_invocation": true} # keep' "$q_dir/agents/openai.yaml" || fail "quoted flow key not flipped back to true"


# Regression: relocating a skill to bundle with leftover allow_implicit fails before any remove/add in both --dry-run and real install
reloc_bad_manifest="$tmp_dir/reloc-bundle-bad.json"
cat >"$reloc_bad_manifest" <<'EOF'
{
  "version": 2,
  "skillsets": {},
  "bundles": { "ml": { "description": "ML" } },
  "skills": [
    { "name": "p3", "source": "acme/manual", "scope": "global", "allow_implicit": false },
    { "name": "reloc-bundle", "source": "acme/manual", "scope": "bundle", "group": "ml", "allow_implicit": false }
  ]
}
EOF
mkdir -p "$HOME/.agents/skills/reloc-bundle" "$HOME/.agents/skills/p3/agents"
printf 'policy:\n  allow_implicit_invocation: true # keep\n' >"$HOME/.agents/skills/p3/agents/openai.yaml"
before_reloc_yaml="$(cat "$HOME/.agents/skills/p3/agents/openai.yaml")"
for rflag in --dry-run --skip-context7-setup; do
  : >"$NPX_LOG"
  if SKILLS_MANIFEST="$reloc_bad_manifest" bash "$repo_root/scripts/install-skills.sh" "$rflag" >/dev/null 2>"$tmp_dir/reloc-bad.err"; then
    fail "relocated bundle with allow_implicit must fail under $rflag"
  fi
  [[ ! -s "$NPX_LOG" ]] || fail "relocated bundle with allow_implicit ran npx under $rflag: $(cat "$NPX_LOG")"
  [[ "$(cat "$HOME/.agents/skills/p3/agents/openai.yaml")" == "$before_reloc_yaml" ]] || fail "relocated bundle with allow_implicit mutated p3 under $rflag"
done

# Legal bundle relocation still removes global copy and preserves block comment on p3
reloc_ok_manifest="$tmp_dir/reloc-bundle-ok.json"
cat >"$reloc_ok_manifest" <<'EOF'
{
  "version": 2,
  "skillsets": {},
  "bundles": { "ml": { "description": "ML" } },
  "skills": [
    { "name": "p3", "source": "acme/manual", "scope": "global", "allow_implicit": false },
    { "name": "reloc-bundle", "source": "acme/manual", "scope": "bundle", "group": "ml" }
  ]
}
EOF
: >"$NPX_LOG"
SKILLS_MANIFEST="$reloc_ok_manifest" bash "$repo_root/scripts/install-skills.sh" --skip-context7-setup >/dev/null
grep -qxF -- "$PWD|-y skills remove reloc-bundle -g -y" "$NPX_LOG" || fail "legal bundle relocation did not remove global copy"
grep -qxF '  allow_implicit_invocation: false # keep' "$HOME/.agents/skills/p3/agents/openai.yaml" || fail "lost block inline comment on policy flag"

for bad_kind in source group; do
  bad_skillset_manifest="$tmp_dir/bad-skillset-${bad_kind}.json"
  if [[ "$bad_kind" == source ]]; then
    bad_skillset_entry='{ "name": "bad-skillset", "source": { "toString": null }, "scope": "skillset", "group": "tools" }'
  else
    bad_skillset_entry='{ "name": "bad-skillset", "source": "acme/tools", "scope": "skillset", "group": { "toString": null } }'
  fi
  cat >"$bad_skillset_manifest" <<EOF
{
  "version": 2,
  "skillsets": { "tools": { "description": "Tools" } },
  "bundles": {},
  "skills": [
    { "name": "p3", "source": "acme/manual", "scope": "global", "allow_implicit": false },
    { "name": "moved-skillset", "source": "acme/tools", "scope": "skillset", "group": "tools" },
    $bad_skillset_entry
  ]
}
EOF
  mkdir -p "$HOME/.agents/skills/moved-skillset" "$HOME/.agents/skills/p3/agents"
  printf -- '---\nname: p3\ndescription: d\n---\nbody\n' >"$HOME/.agents/skills/p3/SKILL.md"
  printf 'policy:\n  allow_implicit_invocation: true\n' >"$HOME/.agents/skills/p3/agents/openai.yaml"
  before_bad_md="$(cat "$HOME/.agents/skills/p3/SKILL.md")"
  before_bad_yaml="$(cat "$HOME/.agents/skills/p3/agents/openai.yaml")"
  for bad_flag in --dry-run --skip-context7-setup; do
    : >"$NPX_LOG"
    if SKILLS_MANIFEST="$bad_skillset_manifest" bash "$repo_root/scripts/install-skills.sh" "$bad_flag" >"$tmp_dir/bad-skillset.out" 2>"$tmp_dir/bad-skillset.err"; then
      fail "unstringifiable skillset $bad_kind must fail under $bad_flag"
    fi
    [[ ! -s "$tmp_dir/bad-skillset.out" ]] || fail "unstringifiable skillset $bad_kind emitted partial output under $bad_flag: $(cat "$tmp_dir/bad-skillset.out")"
    [[ ! -s "$NPX_LOG" ]] || fail "unstringifiable skillset $bad_kind ran npx under $bad_flag: $(cat "$NPX_LOG")"
    [[ "$(cat "$HOME/.agents/skills/p3/SKILL.md")" == "$before_bad_md" ]] || fail "unstringifiable skillset $bad_kind mutated SKILL.md under $bad_flag"
    [[ "$(cat "$HOME/.agents/skills/p3/agents/openai.yaml")" == "$before_bad_yaml" ]] || fail "unstringifiable skillset $bad_kind mutated openai.yaml under $bad_flag"
  done
done

printf '[PASS] install-skills.sh, install-bundle.sh and setup-context7.sh\n'
