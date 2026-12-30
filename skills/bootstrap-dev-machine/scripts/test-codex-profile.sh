#!/usr/bin/env bash
set -euo pipefail
script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
assets_dir="${script_dir}/../assets"
tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT

installer="${script_dir}/install-codex-profile.sh"
target="${tmp_dir}/codex"
bash "$installer" --config-dir "$target" --dry-run
[[ ! -e "$target" ]]
bash "$installer" --config-dir "$target"
for file in minimal.config.toml minimal-instructions.md; do
  cmp "${assets_dir}/codex/${file}" "${target}/${file}"
done
uv run --python 3.12 python - "$target/minimal.config.toml" <<'PY'
import sys
import tomllib

with open(sys.argv[1], "rb") as f:
    profile = tomllib.load(f)
assert profile["model"] == "gpt-6.3-astra"
assert profile["model_context_window"] == 600000
PY
bash "$installer" --config-dir "$target"
for file in minimal.config.toml minimal-instructions.md; do
  cmp "${assets_dir}/codex/${file}" "${target}/${file}"
done
printf 'model = "custom"\n' > "${target}/minimal.config.toml"
printf 'custom instructions\n' > "${target}/minimal-instructions.md"
bash "$installer" --config-dir "$target"
[[ "$(cat "${target}/minimal.config.toml")" == 'model = "custom"' ]]
[[ "$(cat "${target}/minimal-instructions.md")" == 'custom instructions' ]]

if command -v zsh >/dev/null 2>&1; then
  mkdir -p "${tmp_dir}/bin"
  cat > "${tmp_dir}/bin/codex" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*"
STUB
  chmod 0755 "${tmp_dir}/bin/codex"

  for rc in "${assets_dir}/zshrc.linux" "${assets_dir}/zshrc.macos"; do
    zsh -n "$rc"
    awk '/^codex\(\) \{/,/^\}/' "$rc" > "${tmp_dir}/codex-fn.zsh"
    [[ -s "${tmp_dir}/codex-fn.zsh" ]] || { printf '[FAIL] codex() missing from %s\n' "$rc" >&2; exit 1; }

    zsh -f -c '
      set -e
      export PATH="$1:$PATH"
      export CODEX_HOME="$2"
      source "$3"
      assert_eq() {
        local got="$1" want="$2"
        if [[ "$got" != "$want" ]]; then
          printf "[FAIL] got=%q want=%q\n" "$got" "$want" >&2
          exit 1
        fi
      }
      assert_eq "$(codex)" "-p minimal"
      assert_eq "$(codex "fix bug")" "-p minimal fix bug"
      assert_eq "$(codex -m gpt-6.2-sol "fix bug")" "-p minimal -m gpt-6.2-sol fix bug"
      assert_eq "$(codex exec "hi")" "-p minimal exec hi"
      assert_eq "$(codex resume --last)" "-p minimal resume --last"
      assert_eq "$(codex -- -p)" "-p minimal -- -p"
      assert_eq "$(codex -- -pother)" "-p minimal -- -pother"
      assert_eq "$(codex -- features)" "-p minimal -- features"
      assert_eq "$(codex -p custom "hi")" "-p custom hi"
      assert_eq "$(codex -pcustom "hi")" "-pcustom hi"
      assert_eq "$(codex -p=custom "hi")" "-p=custom hi"
      assert_eq "$(codex -pother debug prompt-input)" "-pother debug prompt-input"
      assert_eq "$(codex -p=other debug prompt-input)" "-p=other debug prompt-input"
      assert_eq "$(codex --profile=custom "hi")" "--profile=custom hi"
      assert_eq "$(codex exec -pother "hi")" "exec -pother hi"
      assert_eq "$(codex exec -p=other "hi")" "exec -p=other hi"
      assert_eq "$(codex exec --ignore-user-config "hi")" "exec --ignore-user-config hi"
      assert_eq "$(codex mcp list)" "mcp list"
      assert_eq "$(codex plugin list)" "plugin list"
      assert_eq "$(codex features list)" "features list"
      assert_eq "$(codex --disable memories features list)" "--disable memories features list"
      assert_eq "$(codex --disable=memories features list)" "--disable=memories features list"
      assert_eq "$(codex -c model=foo mcp list)" "-c model=foo mcp list"
      assert_eq "$(codex debug models)" "debug models"
      assert_eq "$(codex debug prompt-input)" "debug prompt-input"
      assert_eq "$(codex doctor)" "doctor"
      assert_eq "$(codex --help)" "--help"
      assert_eq "$(codex exec --help)" "exec --help"
      rm -f "$CODEX_HOME/minimal.config.toml"
      assert_eq "$(codex "fix bug")" "fix bug"
    ' _ "${tmp_dir}/bin" "$target" "${tmp_dir}/codex-fn.zsh"
    cp "${assets_dir}/codex/minimal.config.toml" "${target}/minimal.config.toml"
  done
fi

printf '[PASS] Codex minimal profile fidelity, dry run, idempotency, preservation and zsh wrapper\n'
