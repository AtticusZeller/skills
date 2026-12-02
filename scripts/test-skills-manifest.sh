#!/usr/bin/env bash
set -euo pipefail

if [[ -s "$HOME/.nvm/nvm.sh" ]]; then
  # shellcheck disable=SC1091
  . "$HOME/.nvm/nvm.sh"
fi

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
manifest_cli="$repo_root/scripts/skills-manifest.mjs"
tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT

fail() { printf '[FAIL] %s\n' "$*" >&2; exit 1; }

make_skill_body() {
  local name="$1"
  local total_lines="$2"
  local extra_line="${3:-}"
  printf '%s\n' "---" "name: $name" "description: Sample skill." "---" "# $name"
  local written=5
  if [[ -n "$extra_line" ]]; then
    printf '%s\n' "$extra_line"
    written=$((written + 1))
  fi
  while ((written < total_lines)); do
    printf 'Line %d.\n' "$written"
    written=$((written + 1))
  done
}

run_check() {
  local fixture_dir="$1"
  SKILLS_MANIFEST="$fixture_dir/manifests/skills.json" \
    node "$manifest_cli" check "$fixture_dir"
}

f_valid="$tmp_dir/valid"
mkdir -p "$f_valid/manifests" "$f_valid/skills/new-skill"
cat >"$f_valid/manifests/skills.json" <<'EOF'
{
  "version": 2,
  "skills": [
    { "name": "new-skill", "source": "personal", "scope": "global" }
  ]
}
EOF
make_skill_body "new-skill" 50 >"$f_valid/skills/new-skill/SKILL.md"
out="$(run_check "$f_valid" 2>&1)" || fail "valid 50-line skill should pass"
if grep -qF "[WARN]" <<<"$out"; then
  fail "50-line skill should not warn: $out"
fi

make_skill_body "new-skill" 51 >"$f_valid/skills/new-skill/SKILL.md"
out="$(run_check "$f_valid" 2>&1)" || fail "51-line skill should pass with warning"
grep -qF "[WARN] skills/new-skill/SKILL.md: 51 lines" <<<"$out" || fail "missing [WARN] for 51-line skill: $out"

make_skill_body "new-skill" 79 >"$f_valid/skills/new-skill/SKILL.md"
out="$(run_check "$f_valid" 2>&1)" || fail "79-line skill should pass with warning"
grep -qF "[WARN] skills/new-skill/SKILL.md: 79 lines" <<<"$out" || fail "missing [WARN] for 79-line skill: $out"

f_over="$tmp_dir/over-default"
mkdir -p "$f_over/manifests" "$f_over/skills/new-skill"
cp "$f_valid/manifests/skills.json" "$f_over/manifests/skills.json"
make_skill_body "new-skill" 80 >"$f_over/skills/new-skill/SKILL.md"
if out="$(run_check "$f_over" 2>&1)"; then
  fail "80-line new skill must fail (strictly < 80)"
fi
grep -qF "skills/new-skill/SKILL.md" <<<"$out" || fail "missing path in 80-line error: $out"
grep -q "80" <<<"$out" || fail "missing line count in 80-line error: $out"
grep -q "79" <<<"$out" || fail "missing max in 80-line error: $out"

f_legacy="$tmp_dir/legacy-ratchet"
mkdir -p "$f_legacy/manifests" "$f_legacy/skills/bootstrap-dev-machine"
cat >"$f_legacy/manifests/skills.json" <<'EOF'
{
  "version": 2,
  "skills": [
    { "name": "bootstrap-dev-machine", "source": "personal", "scope": "skillset", "group": "machine" }
  ],
  "skillsets": {
    "machine": { "description": "m" }
  }
}
EOF
make_skill_body "bootstrap-dev-machine" 85 >"$f_legacy/skills/bootstrap-dev-machine/SKILL.md"
run_check "$f_legacy" >/dev/null || fail "legacy skill at exact ceiling (85) should pass"
make_skill_body "bootstrap-dev-machine" 86 >"$f_legacy/skills/bootstrap-dev-machine/SKILL.md"
if out="$(run_check "$f_legacy" 2>&1)"; then
  fail "legacy skill over ceiling (86 > 85) must fail"
fi
grep -qF "skills/bootstrap-dev-machine/SKILL.md" <<<"$out" || fail "missing path in legacy error: $out"
grep -q "86" <<<"$out" || fail "missing line count in legacy error: $out"
grep -q "85" <<<"$out" || fail "missing ceiling in legacy error: $out"

f_refs="$tmp_dir/refs"
mkdir -p "$f_refs/manifests" "$f_refs/skills/alpha-skill"
cat >"$f_refs/manifests/skills.json" <<'EOF'
{
  "version": 2,
  "skills": [
    { "name": "alpha-skill", "source": "personal", "scope": "global" },
    { "name": "beta-skill", "source": "acme/skills", "scope": "global" }
  ]
}
EOF
cat >"$f_refs/skills/alpha-skill/SKILL.md" <<'EOF'
---
name: alpha-skill
description: Reference check fixture.
---

# Alpha Skill

Use `/beta-skill`, `/plan`, and `/memory`.
Paths like `/tmp`, `/tmp/foo`, `/dev/null`, `/usr/bin`, `/home/u/x`, `/opt/tool`, `foo/bar`, `/<placeholder>`, and https://example.com/not-a-skill are allowed.
See [guide](/root-relative-link) as well.

```bash
/missing-skill
```

~~~text
/also-fenced
~~~
EOF
run_check "$f_refs" >/dev/null || fail "fenced code block, paths, URLs, and valid refs should pass"

cat >>"$f_refs/skills/alpha-skill/SKILL.md" <<'EOF'

Run /missing-skill, `/missing-tick`, or /missing-dot.
EOF
if out="$(run_check "$f_refs" 2>&1)"; then
  fail "dangling /missing-skill in prose must fail"
fi
grep -qF "skills/alpha-skill/SKILL.md" <<<"$out" || fail "missing path in dangling ref error: $out"
grep -qF "/missing-skill" <<<"$out" || fail "missing dangling ref name in error: $out"
grep -qF "/missing-tick" <<<"$out" || fail "missing inline-code dangling ref in error: $out"
grep -qF "/missing-dot" <<<"$out" || fail "missing sentence-final dangling ref in error: $out"

printf '[PASS] skills-manifest.mjs Layer-2 ratchet and reference checks\n'
