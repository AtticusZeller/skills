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

printf '## Goal\nAlign.\n' >"$tmp_dir/body.md"
printf '[{"name":"enhancement"},{"name":"RFC"}]\n' >"$FAKE_GH/acme_demo-labels.json"
printf '[{"name":"rfc-draft"}]\n' >"$FAKE_GH/other_repo-labels.json"

expect_title() {
  local expected="$1"; shift
  local out
  out="$(python3 "$script" create --body-file "$tmp_dir/body.md" --dry-run "$@")"
  grep -qxF -- "title=$expected" <<<"$out" || fail "expected title=$expected, got:\n$out"
}

expect_title "[RFC] Unified boundary" --title "Unified boundary"
expect_title "[RFC / Roadmap] Q3 milestones" --title "Q3 milestones" --topic "Roadmap"
expect_title "[RFC / Track 1] Sim layer" --title "[rfc/Track 1] Sim layer"
expect_title "[RFC / Roadmap] Q3 milestones" --title "[Roadmap] Q3 milestones"
expect_title "[RFC / Roadmap] Q3 milestones" --title "[RFC] [Roadmap] Q3 milestones"
expect_title "[RFC / Track 2] Q3 milestones" --title "[Roadmap] Q3 milestones" --topic "Track 2"
expect_title "[RFC] Q3 milestones" --title "[RFC / Roadmap] Q3 milestones" --topic "RFC"
expect_title "[RFC / Roadmap] [Sub] Keep detail" --title "[RFC / Roadmap] [Sub] Keep detail"

if python3 "$script" create --title "[RFC]  " --body-file "$tmp_dir/body.md" --dry-run >/dev/null 2>"$tmp_dir/err"; then
  fail "empty summary should fail"
fi
grep -q "non-empty summary" "$tmp_dir/err" || fail "unexpected error: $(cat "$tmp_dir/err")"

python3 "$script" create --title "Boundary split" --topic "Sim" --body-file "$tmp_dir/body.md" >/dev/null
grep -qxF -- "[RFC / Sim] Boundary split" "$FAKE_GH/last-create" || fail "missing normalized create title"
grep -qxF -- "RFC" "$FAKE_GH/last-create" || fail "missing auto-detected RFC label"

rm -f "$FAKE_GH/last-create"
python3 "$script" create --repo other/repo --title "Boundary split" --body-file "$tmp_dir/body.md" >/dev/null
grep -qxF -- "[RFC] Boundary split" "$FAKE_GH/last-create" || fail "missing [RFC] title on other/repo"
if grep -qxF -- "--label" "$FAKE_GH/last-create"; then
  fail "should skip --label when repo lacks rfc label"
fi

printf '{"title":"[Track 1] Legacy title","labels":[{"name":"enhancement"}]}\n' >"$FAKE_GH/acme_demo-issue-12.json"
python3 "$script" edit 12 --body-file "$tmp_dir/body.md" >/dev/null
grep -qxF -- "[RFC / Track 1] Legacy title" "$FAKE_GH/last-edit" || fail "edit failed to normalize legacy title"
grep -qxF -- "--add-label" "$FAKE_GH/last-edit" || fail "edit failed to add RFC label"

printf '{"title":"[RFC / Track 1] Already ok","labels":[{"name":"RFC"}]}\n' >"$FAKE_GH/acme_demo-issue-13.json"
rm -f "$FAKE_GH/last-edit"
python3 "$script" edit 13 >/dev/null
[[ ! -f "$FAKE_GH/last-edit" ]] || fail "noop edit should not call gh issue edit"

python3 "$script" edit 13 --body-file "$tmp_dir/body.md" >/dev/null
grep -qxF -- "--title" "$FAKE_GH/last-edit" && fail "unchanged title should not pass --title"
grep -qxF -- "--add-label" "$FAKE_GH/last-edit" && fail "existing RFC label should not pass --add-label"

echo "[OK] rfc-issue.py"
