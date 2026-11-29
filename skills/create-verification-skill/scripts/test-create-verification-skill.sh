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
expect_problem "a missing Pass: criterion" "has no continuation line starting with Pass:" \
  'sed -i.bak "s/  Pass:/  Result:/" "$skill/features/train.md"' 'mv "$skill/features/train.md.bak" "$skill/features/train.md"'
expect_problem "a non-executable helper" "not executable" \
  'chmod -x "$skill/scripts/doctor.sh"' 'chmod +x "$skill/scripts/doctor.sh"'
expect_problem "an unlinked feature file" "does not link extra.md" \
  'cp "$skill/features/train.md" "$skill/features/extra.md"' 'rm "$skill/features/extra.md"'
expect_problem "a missing section" "no '## Cleanup'" \
  'sed -i.bak "s/^## Cleanup$/## Teardown/" "$skill/SKILL.md"' 'mv "$skill/SKILL.md.bak" "$skill/SKILL.md"'
expect_problem "a missing Claude Code symlink" "missing symlink" \
  'mv "$link" "$tmp/link.bak"' 'mv "$tmp/link.bak" "$link"'
expect_problem "frontmatter without its closing ---" "no closing ---" \
  'sed -i.bak "4d" "$skill/SKILL.md"' 'mv "$skill/SKILL.md.bak" "$skill/SKILL.md"'
expect_problem "Pass: only in the description paragraph" "has no continuation line starting with Pass:" \
  'sed -i.bak -e "s/  Pass:/  Result:/" -e "s/^Training writes checkpoints\.$/Training writes checkpoints. Pass: see below./" "$skill/features/train.md"' \
  'mv "$skill/features/train.md.bak" "$skill/features/train.md"'
expect_problem "a second step without Pass:" 'step "- \*\*Resume.\*\*' \
  'sed -i.bak "/^  Pass: exit code 0/a\\
- **Resume.** \`uv run python train.py --resume\`" "$skill/features/train.md"' \
  'mv "$skill/features/train.md.bak" "$skill/features/train.md"'
expect_problem "an empty Pass:" "has an empty Pass:" \
  'sed -i.bak "s/^  Pass: exit code 0.*/  Pass:/" "$skill/features/train.md"' 'mv "$skill/features/train.md.bak" "$skill/features/train.md"'
expect_problem "a step without a command" "no backticked command" \
  'sed -i.bak "s/^- \*\*Smoke\.\*\* .*/- **Smoke.** run the tiny config/" "$skill/features/train.md"' \
  'mv "$skill/features/train.md.bak" "$skill/features/train.md"'
expect_problem "a feature file without H2 sections" "nohead.md has no H2 sections" \
  'printf "# No headings\n\nJust text.\n" >"$skill/features/nohead.md"' 'rm "$skill/features/nohead.md"'

expect_problem "Pass: only inside the command line" "has no continuation line starting with Pass:" \
  'sed -i.bak -e "/^  Pass: exit code 0/d" -e "s/--tiny\`\$/--tiny\` See Pass: below./" "$skill/features/train.md"' \
  'mv "$skill/features/train.md.bak" "$skill/features/train.md"'
expect_problem "Pass: only in an HTML comment" "has no continuation line starting with Pass:" \
  'sed -i.bak "s/^  Pass: exit code 0.*/  <!-- Pass: exit code 0 -->/" "$skill/features/train.md"' \
  'mv "$skill/features/train.md.bak" "$skill/features/train.md"'
expect_problem "an item that is not a step" "is not a step" \
  'sed -i.bak "/^  Pass: exit code 0/a\\
- \`echo evaluating\`" "$skill/features/train.md"' \
  'mv "$skill/features/train.md.bak" "$skill/features/train.md"'

mkdir -p "$tmp/empty-uv-cache"
if out="$(UV_OFFLINE=1 UV_CACHE_DIR="$tmp/empty-uv-cache" "$check" "$skill" 2>&1)"; then
  fail "check passed although the YAML parser could not run"
fi
grep -q "frontmatter check could not run" <<<"$out" || fail "parser failure not reported: $out"
grep -q '^\[OK\]' <<<"$out" && fail "parser failure printed [OK]"
pass "a frontmatter parser that cannot run fails the check"
long_name="verify-$(printf 'a%.0s' $(seq 1 58))"
long="$tmp/long/$long_name"
mkdir -p "$tmp/long"
cp -R "$skill" "$long"
sed -i.bak "s/^name: verify-demo$/name: $long_name/" "$long/SKILL.md" && rm "$long/SKILL.md.bak"
if out="$("$check" "$long" 2>&1)"; then fail "check passed a 65-character name"; fi
grep -q "is 65 characters" <<<"$out" || fail "check did not report the name length: $out"
pass "check rejects a 65-character skill name"

other="$tmp/other"
mkdir -p "$other/.claude/skills/verify-demo"
if "$scaffold" --repo "$other" --name demo >/dev/null 2>&1; then fail "scaffold accepted a real .claude/skills directory"; fi
[[ ! -e "$other/.agents" ]] || fail "scaffold wrote files before refusing"
if "$scaffold" --repo "$repo" --name Bad_Name >/dev/null 2>&1; then fail "scaffold accepted an invalid name"; fi
pass "scaffold refuses conflicting paths and invalid names"

limit_repo="$tmp/limit"
mkdir -p "$limit_repo"
"$scaffold" --repo "$limit_repo" --name "$(printf 'a%.0s' $(seq 1 57))" >/dev/null || fail "scaffold rejected a 64-character skill name"
if "$scaffold" --repo "$limit_repo" --name "$(printf 'a%.0s' $(seq 1 58))" >/dev/null 2>&1; then
  fail "scaffold accepted a 65-character skill name"
fi
[[ "$(find "$limit_repo/.agents/skills" -mindepth 1 -maxdepth 1 | wc -l)" -eq 1 ]] || fail "rejected name left files"
pass "scaffold counts the verify- prefix in the 64-character limit"

outside="$tmp/outside"
mkdir -p "$outside/target" "$tmp/out-a/.agents/skills" "$tmp/out-b/.claude"
ln -s "$outside/target" "$tmp/out-a/.agents/skills/verify-demo"
if "$scaffold" --repo "$tmp/out-a" --name demo >/dev/null 2>&1; then fail "scaffold wrote through an outside skill directory"; fi
[[ -z "$(ls -A "$outside/target")" && ! -e "$tmp/out-a/.claude" ]] || fail "outside skill directory layout was written to"
ln -s "$outside" "$tmp/out-b/.claude/skills"
if "$scaffold" --repo "$tmp/out-b" --name demo >/dev/null 2>&1; then fail "scaffold linked from an outside .claude/skills"; fi
[[ ! -e "$tmp/out-b/.agents" && ! -e "$outside/verify-demo" && ! -L "$outside/verify-demo" ]] ||
  fail "outside .claude/skills layout was written to"
pass "scaffold refuses destinations that resolve outside the repository and writes nothing"

nl="$tmp/nl"
canonical="$nl/canonical"
lookalike="$nl/canonical"$'\n'
mkdir -p "$canonical/.agents/skills/verify-demo" "$lookalike/.agents/skills"
ln -s "$canonical/.agents/skills/verify-demo" "$lookalike/.agents/skills/verify-demo"
if "$scaffold" --repo "$lookalike" --name demo >/dev/null 2>&1; then fail "scaffold accepted a repository path ending in a newline"; fi
ln -s "$lookalike" "$nl/alias"
if "$scaffold" --repo "$nl/alias" --name demo >/dev/null 2>&1; then fail "scaffold accepted a repository resolving to a path with a newline"; fi
[[ -z "$(ls -A "$canonical/.agents/skills/verify-demo")" && ! -e "$lookalike/.claude" ]] ||
  fail "a control-character layout was written to"
pass "scaffold refuses repository paths with control characters and writes nothing"
