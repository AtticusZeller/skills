#!/usr/bin/env bash
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
map="$here/codebase-map"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
unset UV_DEFAULT_INDEX PIP_INDEX_URL

fail() {
  echo "test-codebase-map: $*" >&2
  exit 1
}

repo="$tmp/work/demo"
mkdir -p "$repo/src/pkg" "$repo/configs"
git -C "$repo" init -q -b main
echo 'print("train")' >"$repo/src/pkg/train.py"
echo 'lr: 1' >"$repo/configs/base.yaml"
git -C "$repo" add .
git -C "$repo" -c user.name=t -c user.email=t@example.invalid commit -q -m init
git -C "$repo" remote add origin git@github.com:someone/demo-repo.git
sha="$(git -C "$repo" rev-parse --short=12 HEAD)"

out="$("$map" target --repo "$repo" --out-dir "$tmp/maps")"
doc="$(sed -n 1p <<<"$out")"
snapshot="$(sed -n 2p <<<"$out")"
[[ "$doc" == "$tmp/maps/demo-repo-$sha.md" ]] || fail "unexpected target path: $doc"
[[ -d "$tmp/maps" ]] || fail "target did not create the map directory"
[[ "$snapshot" == *"branch \`main\`, commit \`$sha\`"* ]] || fail "unexpected snapshot: $snapshot"
[[ "$snapshot" != *Uncommitted* ]] || fail "clean tree reported as dirty"

echo 'lr: 2' >"$repo/configs/base.yaml"
dirty="$("$map" target --repo "$repo" --out-dir "$tmp/maps" | sed -n 2p)"
[[ "$dirty" == *"Uncommitted changes in 1 tracked file(s)"* ]] || fail "dirty tree not reported: $dirty"
git -C "$repo" checkout -q -- configs/base.yaml

cat >"$doc" <<EOF
# demo-repo codebase map

$snapshot

Entry: \`src/pkg/train.py\` reads \`configs/base.yaml\` and \`configs/missing.yaml\`.

\`\`\`text
pkg/
  train.py        training entry
  gone.py         removed file
\`\`\`

\`\`\`mermaid
flowchart LR
  A["train"] --> B["checkpoint"]
\`\`\`
EOF

report="$("$map" check "$doc" --repo "$repo" --mermaid-json "$tmp/mermaid.json")"
grep -q '^2 path(s) match nothing at HEAD:' <<<"$report" || fail "unexpected report: $report"
grep -qx '  configs/missing.yaml' <<<"$report" || fail "missing.yaml not reported"
grep -qx '  gone.py' <<<"$report" || fail "gone.py not reported"
[[ "$(cat "$tmp/mermaid.json")" == '["flowchart LR\n  A[\"train\"] --> B[\"checkpoint\"]\n"]' ]] ||
  fail "unexpected mermaid json: $(cat "$tmp/mermaid.json")"

sed '3d' "$doc" >"$tmp/no-header.md"
if "$map" check "$tmp/no-header.md" --repo "$repo" 2>"$tmp/err"; then
  fail "map without the commit header passed"
fi
grep -q 'do not name commit' "$tmp/err" || fail "unexpected header error: $(cat "$tmp/err")"

cp "$doc" "$repo/map.md"
if "$map" check "$repo/map.md" --repo "$repo" 2>"$tmp/err"; then
  fail "map inside the repository passed"
fi
grep -q 'is inside the repository' "$tmp/err" || fail "unexpected location error: $(cat "$tmp/err")"

echo "test-codebase-map: ok"
