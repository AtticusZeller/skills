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

commit() {
  git -C "$repo" add -A
  git -C "$repo" -c user.name=t -c user.email=t@example.invalid commit -q -m "$1"
}

lines() {   # command... -> out array (no mapfile: macOS bash 3.2)
  out=()
  local line
  while IFS= read -r line; do out+=("$line"); done < <("$@")
}

expect_fail() {   # pattern command...
  local pattern="$1"
  shift
  if "$@" >"$tmp/out" 2>"$tmp/err"; then
    fail "expected failure ($pattern): $*"
  fi
  grep -q "$pattern" "$tmp/err" || fail "unexpected error for $*: $(cat "$tmp/err")"
}

repo="$tmp/work/demo"
maps="$tmp/maps"
mkdir -p "$repo/src/pkg" "$repo/configs"
git -C "$repo" init -q -b main
echo 'mode = "old"' >"$repo/src/pkg/dispatch.py"
echo 'lr: 1' >"$repo/configs/base.yaml"
echo 'x' >"$repo/配置.py"
commit root
git -C "$repo" -c user.name=t -c user.email=t@example.invalid tag -a v1 -m 'root release'
root="$(git -C "$repo" rev-parse HEAD)"
git -C "$repo" branch topic
echo 'mode = "new"' >"$repo/src/pkg/dispatch.py"
echo 'all:' >"$repo/Makefile"
printf 'version.txt export-subst\nignored.txt export-ignore\n' >"$repo/.gitattributes"
echo "\$Format:%H\$" >"$repo/version.txt"
echo 'kept' >"$repo/ignored.txt"
printf '#!/bin/sh\n' >"$repo/run.sh"
chmod +x "$repo/run.sh"
ln -s src/pkg/dispatch.py "$repo/link.py"
commit second
git -C "$repo" remote add origin git@github.com:someone/demo-repo.git
sha="$(git -C "$repo" rev-parse HEAD)"

# target: map file, exported source, snapshot line with the full commit
echo 'mode = "dirty"' >"$repo/src/pkg/dispatch.py"
lines "$map" target --repo "$repo" --out-dir "$maps"
[[ "${out[0]}" == "$maps/demo-repo-${sha:0:12}.md" ]] || fail "unexpected map file: ${out[0]}"
[[ "${out[1]}" == "$maps/demo-repo-${sha:0:12}/" ]] || fail "unexpected source dir: ${out[1]}"
[[ "${out[2]}" == "> Snapshot: \`demo-repo\` ref \`main\`, commit \`$sha\` ("*")."*"Uncommitted changes in 1 tracked file(s)"* ]] ||
  fail "unexpected snapshot: ${out[2]}"
[[ "$(cat "${out[1]}src/pkg/dispatch.py")" == 'mode = "new"' ]] || fail "export read the dirty working tree"
# the export holds the commit's blobs: no export-subst expansion, no export-ignore omission
src="${out[1]}"
[[ "$(cat "${src}version.txt")" == "$(git -C "$repo" show HEAD:version.txt)" ]] ||
  fail "export-subst was applied: $(cat "${src}version.txt")"
[[ "$(cat "${src}ignored.txt" 2>/dev/null)" == 'kept' ]] || fail "export-ignore dropped ignored.txt"
[[ -x "${src}run.sh" ]] || fail "executable bit lost"
[[ -L "${src}link.py" && "$(readlink "${src}link.py")" == src/pkg/dispatch.py ]] || fail "symlink not kept"
git -C "$repo" checkout -q -- src/pkg/dispatch.py
snapshot="$("$map" target --repo "$repo" --out-dir "$maps" | sed -n 3p)"
[[ "$snapshot" != *Uncommitted* ]] || fail "clean tree reported as dirty"

# target --rev: the export holds that branch's files, not the checkout's
lines "$map" target --repo "$repo" --rev topic --out-dir "$maps"
[[ "$(cat "${out[1]}src/pkg/dispatch.py")" == 'mode = "old"' ]] || fail "--rev topic exported the checkout"
[[ ! -e "${out[1]}Makefile" ]] || fail "--rev topic export contains a file from main"

# annotated tag: peeled to its commit, snapshot stays one line
lines "$map" target --repo "$repo" --rev v1 --out-dir "$maps"
[[ "${#out[@]}" == 3 ]] || fail "annotated tag produced ${#out[@]} lines: ${out[*]}"
[[ "${out[2]}" == *"ref \`v1\`, commit \`$root\`"* ]] || fail "tag not peeled: ${out[2]}"
expect_fail 'rev-parse' "$map" target --repo "$repo" --rev no-such-ref --out-dir "$maps"

# --out-dir inside the repository: exit 2 before creating anything
for inside in "$repo/maps" "$repo/src/../maps" "$repo"; do
  rc=0
  "$map" target --repo "$repo" --out-dir "$inside" >"$tmp/out" 2>"$tmp/err" || rc=$?
  [[ "$rc" == 2 ]] || fail "--out-dir $inside returned $rc"
  grep -q 'is inside the repository' "$tmp/err" || fail "unexpected error: $(cat "$tmp/err")"
  [[ ! -e "$repo/maps" ]] || fail "--out-dir $inside created $repo/maps"
  [[ -z "$(git -C "$repo" status --porcelain --untracked-files=all)" ]] ||
    fail "--out-dir $inside changed the repository: $(git -C "$repo" status --porcelain)"
done

doc="$maps/demo-repo-${sha:0:12}.md"
space=" "
cat >"$doc" <<EOF
# demo-repo codebase map

$snapshot

Entry: \`src/pkg/dispatch.py\` reads \`configs/base.yaml\` and \`configs/missing.yaml\`; see \`配置.py\`.

\`\`\`text
Makefile          build entry
README            missing, no suffix
pkg/
  dispatch.py · gone.py   dispatch and a removed file
  install-*.sh            globs are skipped
\`\`\`

\`\`\`mermaid${space}
flowchart LR
  A["dispatch"] --> B["checkpoint"]
\`\`\`
EOF

report="$("$map" check "$doc" --repo "$repo" --mermaid-json "$tmp/mermaid.json")"
grep -q "^3 path(s) match nothing at HEAD (${sha:0:12}):" <<<"$report" || fail "unexpected report: $report"
for missing in configs/missing.yaml README gone.py; do
  grep -qx "  $missing" <<<"$report" || fail "$missing not reported: $report"
done
[[ "$(cat "$tmp/mermaid.json")" == '["flowchart LR\n  A[\"dispatch\"] --> B[\"checkpoint\"]\n"]' ]] ||
  fail "mermaid block with a trailing space after the info string was missed: $(cat "$tmp/mermaid.json")"
! grep -q warning <<<"$report" || fail "unexpected warning: $report"

# --rev topic: the snapshot must name topic's commit, and paths are checked at topic
expect_fail 'snapshot line names commit' "$map" check "$doc" --repo "$repo" --rev topic
sed "s/commit \`$sha\`/commit \`$root\`/" "$doc" >"$tmp/topic.md"
report="$("$map" check "$tmp/topic.md" --repo "$repo" --rev topic)"
grep -qx '  Makefile' <<<"$report" || fail "Makefile not reported at topic: $report"

# reviewer counterexample: stale snapshot commit, current SHA elsewhere in the header
{
  echo '# demo-repo codebase map'
  echo
  echo "> Snapshot: \`demo-repo\` ref \`main\`, commit \`$root\` (2026-01-01)."
  echo
  echo "Compared with $sha"
} >"$tmp/stale.md"
expect_fail 'snapshot line names commit' "$map" check "$tmp/stale.md" --repo "$repo"

sed '3d' "$doc" >"$tmp/no-header.md"
expect_fail "need exactly one '> Snapshot:' line" "$map" check "$tmp/no-header.md" --repo "$repo"
sed "3s/commit \`$sha\`/commit \`${sha:0:12}\`/" "$doc" >"$tmp/short.md"
expect_fail 'no full commit SHA' "$map" check "$tmp/short.md" --repo "$repo"

cp "$doc" "$repo/map.md"
expect_fail 'is inside the repository' "$map" check "$repo/map.md" --repo "$repo"
rm "$repo/map.md"

{
  head -4 "$doc"
  cat <<'EOF'
```mermaid
flowchart LR
  A["~/.agents/skills"] --> B["x"]
```
EOF
} >"$tmp/tilde.md"
grep -q "contains '~'" <<<"$("$map" check "$tmp/tilde.md" --repo "$repo")" || fail "'~' in a label not warned"
head -4 "$doc" >"$tmp/no-diagram.md"
grep -q 'no mermaid block was found' <<<"$("$map" check "$tmp/no-diagram.md" --repo "$repo" --mermaid-json "$tmp/m.json")" ||
  fail "missing diagrams not warned"

[[ -z "$(git -C "$repo" status --porcelain)" ]] || fail "the repository changed: $(git -C "$repo" status --porcelain)"
echo "test-codebase-map: ok"
