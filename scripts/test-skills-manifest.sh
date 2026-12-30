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

make_fixture() {
  local fixture_dir="$1" name entry
  shift
  mkdir -p "$fixture_dir/manifests"
  for name in bootstrap-dev-machine remote-machines; do
    mkdir -p "$fixture_dir/skills/$name"
    make_skill_body "$name" 5 >"$fixture_dir/skills/$name/SKILL.md"
  done
  {
    printf '%s\n' '{' '  "version": 2,' '  "skillsets": { "machine": { "description": "m" } },' '  "skills": [' \
      '    { "name": "bootstrap-dev-machine", "source": "personal", "scope": "skillset", "group": "machine" },'
    printf '%s' '    { "name": "remote-machines", "source": "personal", "scope": "global" }'
    for entry in "$@"; do
      printf ',\n    %s' "$entry"
    done
    printf '\n  ]\n}\n'
  } >"$fixture_dir/manifests/skills.json"
}

f_valid="$tmp_dir/valid"
new_skill='{ "name": "new-skill", "source": "personal", "scope": "global" }'
make_fixture "$f_valid" "$new_skill"
mkdir -p "$f_valid/skills/new-skill"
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

f_invalid="$tmp_dir/invalid-invocation"
make_fixture "$f_invalid" '{ "name": "extra", "source": "acme/skills", "scope": "bundle", "group": "ml", "allow_implicit": false }'
if out="$(run_check "$f_invalid" 2>&1)"; then fail "bundle accepted an invocation override"; fi
grep -qF 'allow_implicit is only supported for third-party global skills' <<<"$out" || fail "missing invocation error: $out"

f_over="$tmp_dir/over-default"
make_fixture "$f_over" "$new_skill"
mkdir -p "$f_over/skills/new-skill"
make_skill_body "new-skill" 80 >"$f_over/skills/new-skill/SKILL.md"
if out="$(run_check "$f_over" 2>&1)"; then
  fail "80-line new skill must fail (strictly < 80)"
fi
grep -qF "skills/new-skill/SKILL.md" <<<"$out" || fail "missing path in 80-line error: $out"
grep -q "80" <<<"$out" || fail "missing line count in 80-line error: $out"
grep -q "79" <<<"$out" || fail "missing max in 80-line error: $out"

f_legacy="$tmp_dir/legacy-ratchet"
make_fixture "$f_legacy"
make_skill_body "bootstrap-dev-machine" 85 >"$f_legacy/skills/bootstrap-dev-machine/SKILL.md"
make_skill_body "remote-machines" 95 >"$f_legacy/skills/remote-machines/SKILL.md"
run_check "$f_legacy" >/dev/null || fail "legacy skills at their exact ceilings (85 and 95) should pass"
mv "$f_legacy/skills/remote-machines" "$tmp_dir/remote-machines"
if out="$(run_check "$f_legacy" 2>&1)"; then
  fail "a deleted legacy skill directory must fail"
fi
grep -qFx '[FAIL] orphan legacy ratchet: remote-machines has no skill directory under skills/' <<<"$out" ||
  fail "missing orphan ratchet error for remote-machines: $out"
mv "$tmp_dir/remote-machines" "$f_legacy/skills/remote-machines"
make_skill_body "bootstrap-dev-machine" 86 >"$f_legacy/skills/bootstrap-dev-machine/SKILL.md"
if out="$(run_check "$f_legacy" 2>&1)"; then
  fail "legacy skill over ceiling (86 > 85) must fail"
fi
grep -qF "skills/bootstrap-dev-machine/SKILL.md" <<<"$out" || fail "missing path in legacy error: $out"
grep -q "86" <<<"$out" || fail "missing line count in legacy error: $out"
grep -q "85" <<<"$out" || fail "missing ceiling in legacy error: $out"

f_refs="$tmp_dir/refs"
make_fixture "$f_refs" \
  '{ "name": "alpha-skill", "source": "personal", "scope": "global" }' \
  '{ "name": "beta-skill", "source": "acme/skills", "scope": "global" }'
mkdir -p "$f_refs/skills/alpha-skill"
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

f_deps="$tmp_dir/dependencies"
make_fixture "$f_deps" \
  '{ "name": "coordinate", "source": "personal", "scope": "global" }' \
  '{ "name": "verify-pr", "source": "personal", "scope": "global" }' \
  '{ "name": "external-2", "source": "external-managed" }'
skill=coordinate/SKILL.md
playbook=coordinate/playbooks/issue-free.md
lenses=verify-pr/references/review-lenses.md
mkdir -p "$f_deps/skills/coordinate/"{playbooks,references} "$f_deps/skills/verify-pr/references"
make_skill_body verify-pr 5 >"$f_deps/skills/verify-pr/SKILL.md"

declare_requirements() {
  printf '%s\n' '---' 'metadata:' "$2" '---' '# Instructions' >"$f_deps/skills/$1"
  if [[ $1 == "$lenses" ]]; then
    printf '## %s\nCheck.\n' Architecture Correctness Contract Challenger 'Internal return only' >>"$f_deps/skills/$1"
  fi
}

declare_requirements "$skill" '  requires: remote-machines external-2'
declare_requirements "$playbook" $'  sources: .\n  sources-verify-pr: verify-pr\n  requires: external-2\n  requires-owner: coordinate'
declare_requirements "$lenses" $'  requires: coordinate\n  requires-contract: external-2'
printf '%s\n' 'metadata:' '  requires: body-only' >>"$f_deps/skills/$skill"
run_check "$f_deps" >/dev/null || fail "valid skill, playbook and review sources and dependencies should pass"

reject_requirements() {
  local file="$1" declaration="$2" expected="$3" out
  declare_requirements "$file" "$declaration"
  if out="$(run_check "$f_deps" 2>&1)"; then
    fail "accepted $file: $declaration"
  fi
  [[ "$out" == *"skills/$file"*"$expected"* ]] || fail "unexpected dependency error for $declaration: $out"
}

for value in '' '[coordinate]' '"coordinate"' "'coordinate'" 'bad--name' 'BadName' $'\n    - coordinate' $'coordinate\n    verify-pr'; do
  reject_requirements "$skill" "  requires: $value" 'invalid requires'
done
reject_requirements "$skill" '    requires: coordinate' 'invalid requires'
reject_requirements "$skill" $'other:\n  requires: coordinate' 'invalid requires'
reject_requirements "$skill" '  requires: external-2 missing-skill' 'missing-skill'
reject_requirements "$skill" '  requires-owner: coordinate' 'invalid requires-owner'
for value in '' '.' 'coordinate' '[references/guide.md]' 'references/../secret.md' '/etc/passwd' 'references/a/b.md' 'references/a.txt' $'references/guide.md\n    references/b.md'; do
  reject_requirements "$skill" "  sources: $value" 'invalid sources'
done
reject_requirements "$skill" '  sources-owner: references/guide.md' 'invalid sources-owner'
reject_requirements "$skill" '  sources: references/guide.md' 'missing source'
guide="$f_deps/skills/coordinate/references/guide.md"
printf '%s\n' '---' 'metadata:' '---' ' ' >"$guide"
reject_requirements "$skill" '  sources: references/guide.md' 'empty source'
ln -s ../SKILL.md "${guide%/*}/escape.md"
reject_requirements "$skill" '  sources: references/escape.md' 'outside references'
printf '# Guide\n' >"$guide"
declare_requirements "$skill" $'  sources: references/guide.md\n  requires: external-2'
run_check "$f_deps" >/dev/null || fail 'valid local attachment should pass'
reject_requirements "$playbook" '  requires-owenr: coordinate' 'invalid requires-owenr'
reject_requirements "$playbook" '  requires-scout: coordinate' 'invalid requires-scout'
reject_requirements "$playbook" '  requires-verify-pr: missing-skill' 'missing-skill'
reject_requirements "$playbook" '  sources-verify-pr: verify-pr' 'missing sources for owner'
reject_requirements "$playbook" '  sources-owenr: .' 'invalid sources-owenr'
reject_requirements "$playbook" '  sources: missing-skill' 'unknown skill'
reject_requirements "$playbook" '  sources: external-2' 'sibling skill'
reject_requirements "$playbook" '  sources: ../verify-pr' 'invalid sources'
reject_requirements "$playbook" $'  sources: .\n  sources: verify-pr' 'invalid sources'
declare_requirements "$playbook" $'  sources: .\n  requires-verifier: verify-pr'
reject_requirements "$lenses" '  requires-conract: coordinate' 'invalid requires-conract'
reject_requirements "$lenses" '  sources: .' 'invalid sources'
reject_requirements "$lenses" '  requires-contract: missing-skill' 'missing-skill'
for title in 'Architecture' 'Challenger' 'Internal return only'; do
  declare_requirements "$lenses" '  requires-contract: external-2'
  sed -i.bak "/^## $title\$/d" "$f_deps/skills/$lenses"
  if out="$(run_check "$f_deps" 2>&1)"; then fail "accepted missing section: $title"; fi
  [[ "$out" == *"skills/$lenses"*"## $title"* ]] || fail "unexpected missing section error: $out"
done
printf '%s\n' '---' 'metadata:' '  requires: coordinate' >"$f_deps/skills/$lenses"
if out="$(run_check "$f_deps" 2>&1)"; then fail 'accepted unterminated frontmatter'; fi
[[ "$out" == *"skills/$lenses"*'unterminated frontmatter'* ]] || fail "unexpected frontmatter error: $out"

declare_requirements "$lenses" '  requires-contract: external-2'
route=coordinate/playbooks/issue-delivery.md
roots=$'  sources-plan-issue: remote-machines\n  sources-ship-issue: coordinate\n  sources-verify-pr: verify-pr'
reject_requirements "$route" "$roots"$'\n  requires: coordinate' 'unattached'
reject_requirements "$route" "$roots"$'\n  requires-plan-issue: coordinate' 'unattached'
declare_requirements "$route" "$roots"
reject_requirements coordinate/playbooks/unlisted.md '  sources: .' 'unattached'
printf '# Routing notes\n' >"$f_deps/skills/coordinate/playbooks/unlisted.md"

worker=coordinate/references/worker.md
reject_requirements "$worker" '  sources: .' 'invalid sources'
reject_requirements "$worker" '  requires: [coordinate]' 'invalid requires'
reject_requirements "$worker" '  requires: missing-skill' 'missing-skill'
reject_requirements "$worker" '  requires-owner: coordinate' 'invalid requires-owner'
declare_requirements "$worker" '  requires: external-2'
run_check "$f_deps" >/dev/null || fail "valid worker dependency should pass"

for style in '>' '|' '>-' '|+'; do
  printf '%s\n' '---' 'name: coordinate' "description: $style" '  This task' '  requires' '  requires-approval flag.' \
    '  requires: prose, not a dependency' '  sources: prose' 'metadata:' '  requires: external-2' '---' '# Instructions' >"$f_deps/skills/$skill"
  run_check "$f_deps" >/dev/null || fail "description block $style should not declare dependencies"
done

reject_requirements "$skill" $'description: >\n  requires: prose\nmetadata:\n  requires: after-scalar' 'after-scalar'
printf '%s\n' '---' 'name: coordinate' 'description: This task' '  requires' '  requires-approval flag.' \
  '---' '# Instructions' >"$f_deps/skills/$skill"
run_check "$f_deps" >/dev/null || fail "wrapped description prose is not a dependency key"

mkdir -p "$f_deps/skills/coordinate/scripts" "$f_deps/skills/verify-pr/scripts"
printf '# Routing notes\n' >"$f_deps/skills/$route"
printf '%s\n' 'DISPATCH_ROLES = {"issue-free": {"writer": (), "reader": ()}}' >"$f_deps/skills/coordinate/scripts/handoff.py"
custom=$'  sources-writer: .\n  sources-reader: verify-pr'
declare_requirements "$playbook" "$custom"$'\n  requires-writer: coordinate'
run_check "$f_deps" >/dev/null || fail 'local dispatch roles and fallback review roles should pass'
reject_requirements "$playbook" "$custom"$'\n  requires-reader: coordinate' 'invalid requires-reader'
declare_requirements "$playbook" "$custom"
printf '%s\n' 'REVIEW_ROLES = ("contract",)' >"$f_deps/skills/verify-pr/scripts/review_context.py"
reject_requirements "$lenses" '  requires-architecture: external-2' 'invalid requires-architecture'
printf '# Lenses\n## Contract\nCheck.\n## Internal return only\nReturn.\n' >"$f_deps/skills/$lenses"
run_check "$f_deps" >/dev/null || fail 'local review roles should override repository fallback'
printf '%s\n' 'DISPATCH_ROLES = {"missing": {"writer": ()}}' >"$f_deps/skills/coordinate/scripts/handoff.py"
if out="$(run_check "$f_deps" 2>&1)"; then fail 'accepted missing registered playbook'; fi
[[ "$out" == *'missing playbook: missing.md'* ]] || fail "unexpected missing playbook error: $out"

f_readme="$tmp_dir/readme-in-skill"
make_fixture "$f_readme" "$new_skill"
mkdir -p "$f_readme/skills/new-skill/assets"
make_skill_body "new-skill" 10 >"$f_readme/skills/new-skill/SKILL.md"
printf '# template\n' >"$f_readme/skills/new-skill/assets/features-README.template.md"
run_check "$f_readme" >/dev/null || fail "README templates under assets/ must remain allowed"
printf '# skill readme\n' >"$f_readme/skills/new-skill/README.md"
if out="$(run_check "$f_readme" 2>&1)"; then
  fail "README.md inside a skill folder must fail"
fi
grep -qF "skills/new-skill/README.md" <<<"$out" || fail "missing path in skill README error: $out"
grep -qF "do not add README files inside skill folders" <<<"$out" || fail "missing message in skill README error: $out"

f_resolve="$tmp_dir/resolve"
mkdir -p "$f_resolve/manifests"
cat >"$f_resolve/manifests/skills.json" <<'EOF'
{
  "version": 2,
  "skillsets": { "machine": { "description": "m" } },
  "bundles": { "ml": { "description": "ml" } },
  "skills": [
    { "name": "g1", "source": "personal", "scope": "global" },
    { "name": "g2", "source": "personal", "scope": "global" },
    { "name": "t1", "source": "personal", "scope": "skillset", "group": "machine" },
    { "name": "b1", "source": "acme/ml", "scope": "bundle", "group": "ml" },
    { "name": "ext", "source": "external-managed" }
  ]
}
EOF
resolved="$(SKILLS_MANIFEST="$f_resolve/manifests/skills.json" node "$manifest_cli" resolve g1 g2 g1 t1)"
expected_resolved="$(printf 'global\t-\tpersonal\tg1,g2\nskillset\tmachine\tpersonal\tt1')"
[[ "$resolved" == "$expected_resolved" ]] || fail "unexpected resolve output: $resolved"
if SKILLS_MANIFEST="$f_resolve/manifests/skills.json" node "$manifest_cli" resolve nope 2>/dev/null; then
  fail "unknown skill must fail resolve"
fi
if SKILLS_MANIFEST="$f_resolve/manifests/skills.json" node "$manifest_cli" resolve ext 2>/dev/null; then
  fail "external-managed skill must fail resolve"
fi
if SKILLS_MANIFEST="$f_resolve/manifests/skills.json" node "$manifest_cli" resolve b1 2>/dev/null; then
  fail "bundle skill must fail resolve"
fi

printf '[PASS] skills-manifest.mjs Layer-2 ratchet, README, reference, dependency, and resolve checks\n'
