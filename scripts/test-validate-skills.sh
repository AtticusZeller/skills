#!/usr/bin/env bash
# Regression test for scoped and changed validation in scripts/validate-skills.sh.
set -euo pipefail

if [[ -s "$HOME/.nvm/nvm.sh" ]]; then
  # shellcheck disable=SC1091
  . "$HOME/.nvm/nvm.sh"
fi

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT
fail() { printf '[FAIL] %s\n' "$*" >&2; exit 1; }

fix="$tmp_dir/repo"
mkdir -p \
  "$fix/docs" \
  "$fix/scripts" \
  "$fix/manifests" \
  "$fix/skills/repo-docs/scripts" \
  "$fix/skills/bootstrap-dev-machine/assets/agents" \
  "$fix/skills/bootstrap-dev-machine/scripts" \
  "$fix/skills/remote-machines/scripts" \
  "$fix/skills/alpha/scripts" \
  "$fix/skills/beta/scripts"

cp "$repo_root/scripts/validate-skills.sh" "$fix/scripts/"
cp "$repo_root/scripts/skills-manifest.mjs" "$fix/scripts/"
cp "$repo_root/skills/repo-docs/scripts/check-docs.sh" "$fix/skills/repo-docs/scripts/"

printf '# Demo\n\nHuman readme.\n' >"$fix/README.md"
printf '# Demo\n\nAgent guide.\n' >"$fix/AGENTS.md"
printf 'experiments.md\n' >"$fix/docs/.docs-allowlist"
printf '# Experiments\n' >"$fix/docs/experiments.md"
printf '# Common\n\nShared notes.\n' >"$fix/skills/bootstrap-dev-machine/assets/agents/common.md"

make_skill() {
  local name="$1"
  printf -- '---\nname: %s\ndescription: Sample %s skill.\n---\n# %s\n' "$name" "$name" "$name" \
    >"$fix/skills/$name/SKILL.md"
}
make_skill repo-docs
make_skill bootstrap-dev-machine
make_skill remote-machines
make_skill alpha
make_skill beta

cat >"$fix/skills/bootstrap-dev-machine/scripts/test-boot.sh" <<'EOF'
#!/usr/bin/env bash
printf 'bootstrap-dev-machine\n' >>"$TEST_LOG"
EOF
cat >"$fix/skills/alpha/scripts/test-alpha.sh" <<'EOF'
#!/usr/bin/env bash
printf 'alpha\n' >>"$TEST_LOG"
EOF
cat >"$fix/skills/beta/scripts/test-beta.sh" <<'EOF'
#!/usr/bin/env bash
printf 'beta\n' >>"$TEST_LOG"
EOF
cat >"$fix/scripts/test-skills-manifest.sh" <<'EOF'
#!/usr/bin/env bash
printf 'repo-manifest\n' >>"$TEST_LOG"
EOF
cat >"$fix/scripts/test-install-skills.sh" <<'EOF'
#!/usr/bin/env bash
printf 'repo-install\n' >>"$TEST_LOG"
EOF
cat >"$fix/scripts/install-skills.sh" <<'EOF'
#!/usr/bin/env bash
printf 'install-dry-run\n' >>"$TEST_LOG"
EOF
cat >"$fix/scripts/install-bundle.sh" <<'EOF'
#!/usr/bin/env bash
printf 'bundle-list\n' >>"$TEST_LOG"
EOF
chmod +x \
  "$fix/skills/bootstrap-dev-machine/scripts/test-boot.sh" \
  "$fix/skills/alpha/scripts/test-alpha.sh" \
  "$fix/skills/beta/scripts/test-beta.sh" \
  "$fix/scripts/test-skills-manifest.sh" \
  "$fix/scripts/test-install-skills.sh" \
  "$fix/scripts/install-skills.sh" \
  "$fix/scripts/install-bundle.sh"

cat >"$fix/manifests/skills.json" <<'EOF'
{
  "version": 2,
  "skillsets": { "machine": { "description": "m" } },
  "skills": [
    { "name": "repo-docs", "source": "personal", "scope": "global" },
    { "name": "bootstrap-dev-machine", "source": "personal", "scope": "skillset", "group": "machine" },
    { "name": "remote-machines", "source": "personal", "scope": "global" },
    { "name": "alpha", "source": "personal", "scope": "global" },
    { "name": "beta", "source": "personal", "scope": "global" }
  ]
}
EOF

mkdir -p "$tmp_dir/bin"
cat >"$tmp_dir/bin/npx" <<'EOF'
#!/usr/bin/env bash
printf 'npx %s\n' "$*" >>"$TEST_LOG"
EOF
chmod +x "$tmp_dir/bin/npx"
export PATH="$tmp_dir/bin:$PATH"
export TEST_LOG="$tmp_dir/test.log"

git -C "$fix" init -q
git -C "$fix" config user.email "test@example.com"
git -C "$fix" config user.name "Test"
git -C "$fix" add -A
git -C "$fix" commit -q -m "init"

: >"$TEST_LOG"
bash "$fix/scripts/validate-skills.sh" --skill alpha >/dev/null
[[ "$(cat "$TEST_LOG")" == "alpha" ]] || fail "--skill alpha should run only alpha tests, got: $(cat "$TEST_LOG")"

if bash "$fix/scripts/validate-skills.sh" --skill nope 2>/dev/null; then
  fail "unknown --skill must fail"
fi
if bash "$fix/scripts/validate-skills.sh" --base HEAD 2>/dev/null; then
  fail "--base without --changed must fail"
fi

: >"$TEST_LOG"
out="$(bash "$fix/scripts/validate-skills.sh" --changed)"
[[ ! -s "$TEST_LOG" ]] || fail "--changed on clean tree should run no tests, got: $(cat "$TEST_LOG")"
grep -qF 'no changed skills or scripts detected' <<<"$out" || fail "missing clean scoped info message"

printf 'Update alpha.\n' >>"$fix/skills/alpha/SKILL.md"
: >"$TEST_LOG"
bash "$fix/scripts/validate-skills.sh" --changed >/dev/null
[[ "$(cat "$TEST_LOG")" == "alpha" ]] || fail "--changed after editing alpha should run only alpha, got: $(cat "$TEST_LOG")"

git -C "$fix" checkout -- skills/alpha/SKILL.md
printf 'Update beta.\n' >>"$fix/skills/beta/SKILL.md"
git -C "$fix" add skills/beta/SKILL.md
git -C "$fix" commit -q -m "edit beta"
: >"$TEST_LOG"
bash "$fix/scripts/validate-skills.sh" --changed --base HEAD~1 >/dev/null
[[ "$(cat "$TEST_LOG")" == "beta" ]] || fail "--changed --base HEAD~1 should run only beta, got: $(cat "$TEST_LOG")"

printf '# comment\n' >>"$fix/scripts/install-skills.sh"
: >"$TEST_LOG"
bash "$fix/scripts/validate-skills.sh" --changed >/dev/null
expected_repo="$(printf 'repo-manifest\nrepo-install\ninstall-dry-run\nbundle-list')"
[[ "$(cat "$TEST_LOG")" == "$expected_repo" ]] || fail "--changed with script edit should run repo tests, got: $(cat "$TEST_LOG")"

printf '# Stray doc\n' >"$fix/docs/stray.md"
if bash "$fix/scripts/validate-skills.sh" --changed >/dev/null 2>&1; then
  fail "unlisted file under docs/ must fail validate-skills.sh"
fi
rm -f "$fix/docs/stray.md"

printf '[PASS] validate-skills.sh scoped --skill, --changed, and docs allowlist checks\n'
