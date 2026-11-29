#!/usr/bin/env bash
# KEEP: expect_problem takes shell snippets that are eval'd later, so single quotes are intended.
# shellcheck disable=SC2016
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
assets="$here/../assets"
scaffold="$here/scaffold-verify-skill.sh"
check="$here/check-verify-skill.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

fail() { echo "[FAIL] $*" >&2; exit 1; }
pass() { echo "[PASS] $*"; }

repo="$tmp/repo"
mkdir -p "$repo"
skill="$repo/.agents/skills/verify-demo"
link="$repo/.claude/skills/verify-demo"

"$scaffold" --repo "$repo" --name demo >/dev/null
for pair in "SKILL.template.md:SKILL.md" "openai.template.yaml:agents/openai.yaml" \
  "features-README.template.md:features/README.md"; do
  template="${pair%%:*}" target="${pair#*:}"
  diff -u <(sed 's/{{REPO}}/demo/g' "$assets/$template") "$skill/$target" >/dev/null ||
    fail "$target differs from rendered $template"
done
grep -q '{{REPO}}' -r "$skill" && fail "unrendered {{REPO}}"
[[ -L "$link" && "$(readlink "$link")" == "../../.agents/skills/verify-demo" ]] || fail "symlink missing or wrong"
[[ "$(cd "$link" && pwd -P)" == "$(cd "$skill" && pwd -P)" ]] || fail "symlink does not resolve to the skill"
pass "renders every template verbatim and links .claude/skills"

echo "local edit" >>"$skill/SKILL.md"
edited="$(cksum <"$skill/SKILL.md")"
out="$("$scaffold" --repo "$repo" --name demo)"
[[ "$(cksum <"$skill/SKILL.md")" == "$edited" ]] || fail "rerun overwrote an edited file"
[[ "$(grep -c '^kept' <<<"$out")" -eq 4 ]] || fail "rerun did not keep all four paths: $out"
grep -q '^created' <<<"$out" && fail "rerun created something: $out"
pass "rerun is idempotent and keeps local edits"

if out="$("$check" "$skill" 2>&1)"; then fail "check passed on an unfilled scaffold"; fi
grep -q 'unfilled marker' <<<"$out" || fail "check did not report FILL markers: $out"
grep -q 'no feature files' <<<"$out" || fail "check did not report missing features: $out"
pass "check rejects the unfilled scaffold"

cat >"$skill/SKILL.md" <<'EOF'
---
name: verify-demo
description: Verify demo by running its train entry point on CPU; use to prove a change works.
---

# Verify demo

Proves the demo trainer works on CPU in under a minute.

## Launch

`uv sync`

## Doctor

`scripts/doctor.sh`

## Drive

Each run writes to `runs/$RUN`.

## Evidence

Evidence goes to `.verify/$RUN/`.

## Cleanup

Remove `runs/$RUN`.

## Helpers

- `scripts/doctor.sh` prints versions.

## Human checks

none
EOF
cat >"$skill/features/README.md" <<'EOF'
# demo verification map

## Features

- [Train](./train.md) covers the smoke run.
EOF
cat >"$skill/features/train.md" <<'EOF'
# Train

Training writes checkpoints.

## Sub-features

- `train-smoke` runs the tiny config.

## How to reach it

- `uv run python train.py`

## Driving it

- **Smoke.** `uv run python train.py --tiny`
  Pass: exit code 0 and `runs/$RUN/ckpt.pt` exists.

## Gotchas

- none
EOF
mkdir -p "$skill/scripts"
printf '#!/usr/bin/env bash\necho ok\n' >"$skill/scripts/doctor.sh"
chmod +x "$skill/scripts/doctor.sh"
"$check" "$skill" >/dev/null || fail "check rejected a complete skill: $("$check" "$skill" 2>&1)"
pass "check accepts a complete skill"

expect_problem() {   # description pattern mutate restore
  local what="$1" pattern="$2" out
  eval "$3"
  if out="$("$check" "$skill" 2>&1)"; then fail "check passed with $what"; fi
  grep -q "$pattern" <<<"$out" || fail "check did not report $what: $out"
  eval "$4"
  "$check" "$skill" >/dev/null || fail "restore after $what failed"
  pass "check reports $what"
}
expect_problem "a missing Pass: criterion" "no 'Pass:'" \
  'sed -i.bak "s/  Pass:/  Result:/" "$skill/features/train.md"' 'mv "$skill/features/train.md.bak" "$skill/features/train.md"'
expect_problem "a non-executable helper" "not executable" \
  'chmod -x "$skill/scripts/doctor.sh"' 'chmod +x "$skill/scripts/doctor.sh"'
expect_problem "an unlinked feature file" "does not link extra.md" \
  'cp "$skill/features/train.md" "$skill/features/extra.md"' 'rm "$skill/features/extra.md"'
expect_problem "a missing section" "no '## Cleanup'" \
  'sed -i.bak "s/^## Cleanup$/## Teardown/" "$skill/SKILL.md"' 'mv "$skill/SKILL.md.bak" "$skill/SKILL.md"'
expect_problem "a missing Claude Code symlink" "missing symlink" \
  'mv "$link" "$tmp/link.bak"' 'mv "$tmp/link.bak" "$link"'

other="$tmp/other"
mkdir -p "$other/.claude/skills/verify-demo"
if "$scaffold" --repo "$other" --name demo >/dev/null 2>&1; then fail "scaffold accepted a real .claude/skills directory"; fi
[[ ! -e "$other/.agents" ]] || fail "scaffold wrote files before refusing"
if "$scaffold" --repo "$repo" --name Bad_Name >/dev/null 2>&1; then fail "scaffold accepted an invalid name"; fi
pass "scaffold refuses conflicting paths and invalid names"
