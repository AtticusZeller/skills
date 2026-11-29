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
mkdir -p "$HOME/.agents/skills/t1" "$HOME/.claude/skills/b1" "$HOME/.agents/skills/ext" \
  "$HOME/.agents/skills/g1" "$SKILLSETS_DIR/tools"
printf '{"version":2,"skills":{"t1":{},"gone":{}}}\n' >"$SKILLSETS_DIR/tools/skills-lock.json"

mkdir -p "$tmp_dir/bin"
cat >"$tmp_dir/bin/npx" <<'EOF'
#!/usr/bin/env bash
printf '%s|%s\n' "$PWD" "$*" >>"$NPX_LOG"
EOF
chmod +x "$tmp_dir/bin/npx"
export PATH="$tmp_dir/bin:$PATH" NPX_LOG="$tmp_dir/npx.log"

snapshot() { (cd "$tmp_dir" && find home sets -print | sort); }
before="$(snapshot)"
bash "$repo_root/scripts/install-skills.sh" --dry-run >"$tmp_dir/dry"
[[ ! -e "$NPX_LOG" && "$before" == "$(snapshot)" ]] || fail "dry run executed commands or changed files"

expected="$tmp_dir/expected"
cat >"$expected" <<EOF
$PWD|skills remove t1 -g -y
$PWD|skills remove b1 -g -y
$PWD|skills add $repo_root --full-depth --skill g1 -g -a codex -a claude-code -a pi -a antigravity -y
$PWD|skills add acme/skills --skill g2 --skill g3 -g -a codex -a claude-code -a pi -a antigravity -y
$SKILLSETS_DIR/tools|skills remove gone -y
$SKILLSETS_DIR/tools|skills add $repo_root --full-depth --skill t1 -a codex -a claude-code -a pi -a antigravity -y
EOF
bash "$repo_root/scripts/install-skills.sh" --skip-context7-setup >/dev/null
diff -u "$expected" "$NPX_LOG" || fail "install-skills.sh commands"
[[ "$(grep -c '^+' "$tmp_dir/dry")" == 7 ]] || fail "dry run should print 6 skill commands and ctx7 setup"

: >"$NPX_LOG"
bash "$repo_root/scripts/install-bundle.sh" --target "$tmp_dir/proj" ml own >/dev/null
cat >"$expected" <<EOF
$tmp_dir/proj|skills add acme/ml --skill b1 -a codex -a claude-code -a pi -a antigravity -y
$tmp_dir/proj|skills add AtticusZeller/skills --full-depth --skill b2 -a codex -a claude-code -a pi -a antigravity -y
EOF
diff -u "$expected" "$NPX_LOG" || fail "install-bundle.sh commands"

# Capture first: with pipefail, grep -q quitting early would fail the writer with SIGPIPE.
out="$(cd "$tmp_dir/proj" && bash "$repo_root/scripts/install-bundle.sh" --dry-run ml)"
grep -qF "(cd $tmp_dir/proj && npx skills add acme/ml" <<<"$out" ||
  fail "bundle should default to the current directory"
out="$(bash "$repo_root/scripts/install-bundle.sh" --list)"
grep -q '^ml  *b1 ' <<<"$out" || fail "bundle list"
if bash "$repo_root/scripts/install-bundle.sh" nope 2>/dev/null; then fail "unknown bundle accepted"; fi

: >"$NPX_LOG"
mkdir -p "$HOME/.codex" "$HOME/.claude/rules"
: >"$HOME/.claude/rules/context7.md"
printf '# Notes\n\n- keep\n\n<!-- context7 -->\nUse ctx7.\n\n## Steps\n<!-- context7 -->\n' >"$HOME/.codex/AGENTS.md"
bash "$repo_root/scripts/setup-context7.sh" >/dev/null
bash "$repo_root/scripts/setup-context7.sh" >/dev/null
[[ "$(cat "$HOME/.codex/AGENTS.md")" == $'# Notes\n\n- keep' ]] || fail "setup-context7.sh should drop the Context7 block"
[[ ! -e "$HOME/.claude/rules/context7.md" ]] || fail "setup-context7.sh should remove the Claude rule"
[[ "$(grep -c '|ctx7 setup --cli --claude --codex -y$' "$NPX_LOG")" == 2 ]] || fail "setup-context7.sh should run ctx7 setup"

printf '{"version":2,"skills":[{"name":"x","source":"personal","scope":"bundle","group":"none"}]}\n' >"$SKILLS_MANIFEST"
if node "$repo_root/scripts/skills-manifest.mjs" check "$repo_root" 2>/dev/null; then fail "undefined group accepted"; fi

printf '[PASS] install-skills.sh, install-bundle.sh and setup-context7.sh\n'
