#!/usr/bin/env bash
set -euo pipefail

script="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/rfc-issue.py"
tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT

fail() {
  printf '[FAIL] %s\n' "$*" >&2
  exit 1
}

export FAKE_GH="$tmp_dir/gh"
mkdir -p "$FAKE_GH" "$tmp_dir/bin"
cat >"$tmp_dir/bin/gh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
case "$1 $2" in
  "repo view") echo "acme/demo" ;;
  "label list")
    repo=""; shift 2
    while (($#)); do [[ "$1" == -R ]] && { repo="$2"; shift 2; } || shift; done
    file="$FAKE_GH/${repo//\//_}-labels.json"
    [[ -f "$file" ]] && cat "$file" || echo "[]"
    ;;
  "issue view")
    issue="$3"; repo=""; shift 3
    while (($#)); do [[ "$1" == -R ]] && { repo="$2"; shift 2; } || shift; done
    cat "$FAKE_GH/${repo//\//_}-issue-${issue}.json"
    ;;
  "issue create")
    printf '%s\n' "$@" >"$FAKE_GH/last-create"
    echo "https://github.com/acme/demo/issues/101"
    ;;
  "issue edit")
    printf '%s\n' "$@" >"$FAKE_GH/last-edit"
    echo "https://github.com/acme/demo/issues/$3"
    ;;
  *) echo "unsupported gh: $*" >&2; exit 1 ;;
esac
EOF
chmod +x "$tmp_dir/bin/gh"
export PATH="$tmp_dir/bin:$PATH"

printf '[{"name":"enhancement"},{"name":"RFC"}]\n' >"$FAKE_GH/acme_demo-labels.json"
printf '[{"name":"rfc-draft"}]\n' >"$FAKE_GH/other_repo-labels.json"
printf 'Boundary details from file.\n' >"$tmp_dir/modules.md"

out="$("$script" create --title "[Roadmap] Q3 milestones" --goal "Align milestones" --modules "@$tmp_dir/modules.md" --verification "N/A" --open-questions "1) A vs B" --dry-run)"
grep -qxF -- "title=[RFC / Roadmap] Q3 milestones" <<<"$out" || fail "legacy tag not normalized:\n$out"
grep -qxF -- "label=RFC" <<<"$out" || fail "missing auto-detected RFC label:\n$out"
grep -qxF -- "## Goal & Problem" <<<"$out" || fail "missing Goal heading"
grep -qxF -- "Boundary details from file." <<<"$out" || fail "missing @file modules content"
grep -qxF -- "## Expected Verification Evidence" <<<"$out" || fail "missing Verification heading"
grep -qxF -- "## Open Questions" <<<"$out" || fail "missing Open Questions heading"

out="$("$script" create --title "Unified boundary" --goal "G" --modules "M" --verification "V" --dry-run)"
grep -qxF -- "title=[RFC] Unified boundary" <<<"$out" || fail "plain title failed:\n$out"

out="$("$script" create --title "[RFC / Old] Q3" --topic "Track 1" --goal "G" --modules "M" --verification "V" --dry-run)"
grep -qxF -- "title=[RFC / Track 1] Q3" <<<"$out" || fail "topic override failed:\n$out"

if "$script" create --title "[RFC]  " --goal "G" --modules "M" --verification "V" --dry-run >/dev/null 2>"$tmp_dir/err"; then
  fail "empty summary should fail"
fi
grep -q "non-empty summary" "$tmp_dir/err" || fail "unexpected error: $(cat "$tmp_dir/err")"

if "$script" create --title "Missing sections" --goal "G" --dry-run >/dev/null 2>"$tmp_dir/err"; then
  fail "missing required sections should fail"
fi
grep -q -- "--modules" "$tmp_dir/err" || fail "expected missing --modules error: $(cat "$tmp_dir/err")"

printf '## Goal\nOnly goal.\n' >"$tmp_dir/bad-body.md"
if "$script" create --title "Bad file" --body-file "$tmp_dir/bad-body.md" --dry-run >/dev/null 2>"$tmp_dir/err"; then
  fail "body-file missing required sections should fail"
fi
grep -q "missing required section" "$tmp_dir/err" || fail "unexpected body-file error: $(cat "$tmp_dir/err")"

printf '## Goal & Problem\nG\n\n## Modules & Interfaces\nM\n\n## Expected Verification Evidence\nV\n' >"$tmp_dir/good-body.md"
"$script" create --repo other/repo --title "Boundary split" --body-file "$tmp_dir/good-body.md" >/dev/null
grep -qxF -- "[RFC] Boundary split" "$FAKE_GH/last-create" || fail "create with body-file failed"
if grep -qxF -- "--label" "$FAKE_GH/last-create"; then
  fail "should skip --label when repo lacks rfc label"
fi

cat >"$FAKE_GH/acme_demo-issue-12.json" <<'EOF'
{"title":"[Track 1] Legacy title","body":"## Goal & Problem\nOld goal\n\n## Modules & Interfaces\nM\n\n## Expected Verification Evidence\nOld V\n\n## Open Questions\nQ1\n","labels":[{"name":"enhancement"}]}
EOF
"$script" edit 12 --verification "New V" --open-questions "" >/dev/null
grep -qxF -- "[RFC / Track 1] Legacy title" "$FAKE_GH/last-edit" || fail "edit failed to normalize legacy title"
grep -qxF -- "--add-label" "$FAKE_GH/last-edit" || fail "edit failed to add RFC label"
grep -qxF -- "New V" "$FAKE_GH/last-edit" || fail "edit failed to patch verification section"
if grep -qxF -- "## Open Questions" "$FAKE_GH/last-edit"; then
  fail "edit with empty --open-questions should drop Open Questions section"
fi

cat >"$FAKE_GH/acme_demo-issue-13.json" <<'EOF'
{"title":"[RFC / Track 1] Already ok","body":"## Goal & Problem\nG\n","labels":[{"name":"RFC"}]}
EOF
rm -f "$FAKE_GH/last-edit"
"$script" edit 13 >/dev/null
[[ ! -f "$FAKE_GH/last-edit" ]] || fail "noop edit should not call gh issue edit"

echo "[OK] rfc-issue.py"
