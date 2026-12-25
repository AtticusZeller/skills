#!/usr/bin/env bash
set -Eeuo pipefail

usage() {
  cat <<'EOF'
Usage: check-verdict.sh <verdict-file> [--post <PR-URL> [--attach <file>#<alt>...]]
       check-verdict.sh -
       check-verdict.sh -h | --help

Validate a compact verdict. Only --post sends it to the given PR after validation.
Use attachment paths relative to the current working directory or absolute paths.

Checks enforced:
  - Machine-readable header ([VERDICT: PASS|PASS+NOTES|FAIL], head_sha, patch_id, optional rebase_of, concise gates)
  - Compact human-facing layout: required sections (Runtime Evidence, Findings / Follow-ups,
    Human Decision); forbids collapsible <details> audit dumps and duplicate What Shipped sections
  - No fenced code blocks, shell prompts, command chains, or raw CLI dumps
  - No unreplaced <...> template placeholders or template instruction boilerplate
  - Gate badge hygiene: concise (<= 120 chars), and PASS/PASS+NOTES cannot report FAIL or BLOCKED
  - Runtime execution gate: PASS/PASS+NOTES cannot use blocked, missing, or invalid Execution;
    rebase-carry-forward requires rebase_of; not-applicable and blocked require a reason
  - Structured runtime evidence: Execution: independent requires concise non-empty Tested (<= 500 chars),
    Not Covered (Gaps), and Visuals (N/A Visuals requires a concrete reason)
  - Findings-Verdict consistency: Blocking findings require [VERDICT: FAIL]; FAIL requires at least one
    Blocking finding; PASS forbids Non-blocking findings; PASS+NOTES requires Non-blocking findings
    with valid follow-up references

Exit codes:
  0  Verdict passes all checks
  1  Verdict violates one or more contract rules
  2  Invalid usage or unreadable input
EOF
}

die_usage() {
  printf '[ERROR] %s\n' "$*" >&2
  exit 2
}

if (($# == 0)); then
  usage >&2
  die_usage "missing verdict file argument"
fi

case "$1" in
  -h | --help)
    (($# == 1)) || die_usage "unexpected arguments with $1"
    usage
    exit 0
    ;;
  -*)
    if [[ "$1" != "-" ]]; then
      usage >&2
      die_usage "unknown option: $1"
    fi
    ;;
esac

input_path="$1"
shift
post=()
if (($#)); then
  [[ $1 == --post && ${2:-} =~ ^https://[^/]+/[^/]+/[^/]+/pull/[1-9][0-9]*$ ]] || die_usage "expected --post <PR-URL>"
  [[ $input_path != - ]] || die_usage "--post requires a verdict file"
  post=("$2" --body-file -)
  shift 2
  while (($#)); do
    [[ $1 == --attach && -n ${2:-} && $2 != -* ]] || die_usage "expected --attach <file>#<alt>"
    post+=(--attach "$2")
    shift 2
  done
fi
if [[ "$input_path" != "-" ]]; then
  [[ -f "$input_path" && -r "$input_path" ]] || die_usage "cannot read verdict file: $input_path"
fi

command -v python3 >/dev/null 2>&1 || die_usage "python3 is required"

py_code="$(cat <<'PY'
import re
import sys

path = sys.argv[1]
if path == "-":
    raw = sys.stdin.read()
else:
    with open(path, encoding="utf-8", newline="") as fh:
        raw = fh.read()

text = raw.replace("\r\n", "\n").replace("\r", "\n")
lines = text.split("\n")
errors: list[str] = []


def fail(rule: str, msg: str) -> None:
    errors.append(f"[FAIL] {rule}: {msg}")


def is_empty_or_stub(val: str) -> bool:
    cleaned = val.strip().strip("`").strip().lower()
    return cleaned in ("", "-", "...", "tbd", "todo", "none", "none.")


def is_blank_or_placeholder_stub(val: str) -> bool:
    cleaned = val.strip().strip("`").strip().lower()
    return cleaned in ("", "-", "...", "tbd", "todo")


non_empty_indices = [i for i, line in enumerate(lines) if line.strip()]
if not non_empty_indices:
    fail("header", "verdict file is empty")
    for err in errors:
        print(err, file=sys.stderr)
    sys.exit(1)

first_idx = non_empty_indices[0]
first_line = lines[first_idx].strip()
verdict_match = re.match(r"^\[VERDICT:\s*(PASS\+NOTES|PASS|FAIL)\]$", first_line)
verdict = verdict_match.group(1) if verdict_match else None
if verdict is None:
    fail(
        "header",
        f"first non-empty line must be '[VERDICT: PASS|PASS+NOTES|FAIL]', got: {first_line!r}",
    )

header_end = len(lines)
for i in range(first_idx + 1, len(lines)):
    stripped = lines[i].strip()
    if stripped.startswith("### ") or re.match(r"(?i)^<details\b", stripped):
        header_end = i
        break

header_lines = [line.strip() for line in lines[first_idx + 1 : header_end]]
has_head_sha = False
has_patch_id = False
has_rebase_of = False
gates_val: str | None = None

for hline in header_lines:
    if not hline:
        continue
    if re.match(r"^-?\s*head_sha:", hline):
        if re.match(r"^-?\s*head_sha:\s*`?[0-9a-fA-F]{7,40}`?$", hline):
            has_head_sha = True
        else:
            fail("header", f"invalid head_sha line: {hline!r}")
    elif re.match(r"^-?\s*patch_id:", hline):
        if re.match(r"^-?\s*patch_id:\s*`?[0-9a-fA-F]{40}`?$", hline):
            has_patch_id = True
        else:
            fail("header", f"invalid patch_id line (expected 40-char hex): {hline!r}")
    elif re.match(r"^-?\s*rebase_of:", hline):
        if re.match(r"^-?\s*rebase_of:\s*`?[0-9a-fA-F]{7,40}`?$", hline):
            has_rebase_of = True
        else:
            fail("header", f"invalid rebase_of line: {hline!r}")
    elif re.match(r"^-?\s*gates:", hline):
        gm = re.match(r"^-?\s*gates:\s*(.*)$", hline)
        val = gm.group(1).strip() if gm else ""
        if is_empty_or_stub(val):
            fail("header", f"invalid gates line (must state gate status badge): {hline!r}")
        else:
            gates_val = val

if not has_head_sha:
    fail("header", "missing valid '- head_sha: `<sha>`' metadata line")
if not has_patch_id:
    fail("header", "missing valid '- patch_id: `<40-hex>`' metadata line")
if gates_val is None:
    fail("header", "missing valid '- gates: `<status>`' metadata line")
else:
    cleaned_gates = gates_val.strip().strip("`")
    if len(cleaned_gates) > 120:
        fail(
            "header",
            f"'- gates:' is too long ({len(cleaned_gates)} chars > 120); keep it a concise status badge without listing passing checks",
        )
    if verdict in ("PASS", "PASS+NOTES"):
        if re.search(r"(?i)\b(?:fail(?:ed)?|blocked)\b", cleaned_gates):
            fail(
                "header",
                f"cannot issue '[VERDICT: {verdict}]' when '- gates:' reports failure or block ({gates_val!r})",
            )


def split_inline_code(line: str) -> list[tuple[bool, str]]:
    parts: list[tuple[bool, str]] = []
    plain: list[str] = []
    i = 0
    n = len(line)
    while i < n:
        if line[i] == "`":
            run = 1
            while i + run < n and line[i + run] == "`":
                run += 1
            pos = i + run
            close = -1
            while pos < n:
                if line[pos] == "`":
                    crun = 1
                    while pos + crun < n and line[pos + crun] == "`":
                        crun += 1
                    if crun == run:
                        close = pos + crun
                        break
                    pos += crun
                else:
                    pos += 1
            if close != -1:
                if plain:
                    parts.append((False, "".join(plain)))
                    plain.clear()
                parts.append((True, line[i:close]))
                i = close
            else:
                plain.append(line[i : i + run])
                i += run
        else:
            plain.append(line[i])
            i += 1
    if plain:
        parts.append((False, "".join(plain)))
    return parts


def strip_inline_code(line: str) -> str:
    return "".join(chunk for is_code, chunk in split_inline_code(line) if not is_code)


def mask_inline_code(line: str) -> str:
    return "".join("\x00" * len(chunk) if is_code else chunk for is_code, chunk in split_inline_code(line))


fence_char: str | None = None
fence_len = 0
in_fence_by_line: list[bool] = []
details_tag_lines: list[int] = []

for idx, line in enumerate(lines):
    fence_match = re.match(r"^[ \t]*(`{3,}|~{3,})(.*)$", line)
    if fence_match:
        marker, rest = fence_match.group(1), fence_match.group(2)
        if fence_char is None:
            fence_char = marker[0]
            fence_len = len(marker)
            in_fence_by_line.append(True)
            continue
        if marker[0] == fence_char and len(marker) >= fence_len and not rest.strip():
            fence_char = None
            fence_len = 0
            in_fence_by_line.append(True)
            continue
    is_fenced = fence_char is not None
    in_fence_by_line.append(is_fenced)
    if is_fenced:
        continue
    stripped_code = strip_inline_code(line)
    if re.search(r"(?i)</?details(?:\s[^<>]*)?>", stripped_code):
        details_tag_lines.append(idx + 1)

if details_tag_lines:
    line_list = ", ".join(str(n) for n in details_tag_lines)
    fail(
        "layout",
        f"line {line_list}: collapsible '<details>' audit blocks are forbidden; keep verdict concise for human decisions",
    )

sections: dict[str, list[tuple[int, str]]] = {}
section_heading_counts: dict[str, int] = {}
section_keys = {
    "runtime": re.compile(r"^### Runtime Evidence$"),
    "findings": re.compile(r"^### Findings / Follow-ups$"),
    "decision": re.compile(r"^### Human Decision$"),
}
section_labels = {
    "runtime": "### Runtime Evidence",
    "findings": "### Findings / Follow-ups",
    "decision": "### Human Decision",
}
FORBIDDEN_HEADING_RE = re.compile(r"^### What Shipped$", re.IGNORECASE)

current_section = "_preamble"
sections[current_section] = []
line_section: dict[int, str] = {}

for idx, line in enumerate(lines):
    if in_fence_by_line[idx]:
        line_section[idx] = current_section
        continue
    stripped = line.strip()
    if stripped.startswith("### "):
        if FORBIDDEN_HEADING_RE.match(stripped):
            fail(
                "layout",
                f"line {idx + 1}: '### What Shipped' duplicates PR Summary and is forbidden; put mismatches in '### Findings / Follow-ups' and scope details in the Coordinator handoff receipt",
            )
        matched_key = None
        for key, pat in section_keys.items():
            if pat.match(stripped):
                matched_key = key
                break
        if matched_key is not None:
            section_heading_counts[matched_key] = section_heading_counts.get(matched_key, 0) + 1
            if section_heading_counts[matched_key] > 1:
                fail(
                    "layout",
                    f"line {idx + 1}: duplicate section '{section_labels[matched_key]}'",
                )
            current_section = matched_key
        else:
            current_section = f"_other:{stripped}"
        sections.setdefault(current_section, [])
        line_section[idx] = current_section
        continue
    sections.setdefault(current_section, []).append((idx + 1, line))
    line_section[idx] = current_section

for key in ("runtime", "findings", "decision"):
    if key not in section_heading_counts:
        fail("layout", f"missing required section '{section_labels[key]}'")


def has_substantive_content(section_lines: list[tuple[int, str]]) -> bool:
    for _lineno, line in section_lines:
        cleaned = re.sub(r"^[ \t]*(?:[-*+]|\d+[.)])[ \t]+", "", line).strip()
        if cleaned and not is_empty_or_stub(cleaned):
            return True
    return False


if "decision" in sections and not has_substantive_content(sections["decision"]):
    fail(
        "layout",
        "'### Human Decision' must state 'Ready to merge' or specific human decisions / runtime follow-ups",
    )

CLI_PREFIX_RE = re.compile(
    r"^(?:bash|sh|zsh|env|uv|pytest|python3?|pip|node|npm|npx|pnpm|yarn|cargo|go|"
    r"make|cmake|ctest|git|gh|docker|podman|ssh|scp|rsync|curl|wget|ruff|mypy|"
    r"pre-commit|colcon|ros2|kubectl|terraform|\./\S+)(?:\s+\S+)+$"
)
FLAG_RE = re.compile(r"(?:^|\s)--?[a-zA-Z][a-zA-Z0-9_-]*")
SHELL_CHAIN_RE = re.compile(r"(?:\s&&\s|\s\|\|\s)")
BACKTICK_CHAIN_RE = re.compile(r"(?:\s&&\s|\s\|\|\s|\s\|\s|;\s)")

for idx, line in enumerate(lines):
    lineno = idx + 1
    sec = line_section.get(idx, "_preamble")
    if re.match(r"^[ \t]*(?:```|~~~)", line):
        fail(
            "log-noise",
            f"line {lineno}: fenced code blocks and raw log dumps are forbidden in verdict comments",
        )
        continue
    if in_fence_by_line[idx]:
        continue
    if re.match(r"^\s*\$\s+\S+", line):
        fail(
            "log-noise",
            f"line {lineno}: shell prompt command line is forbidden in verdict comments",
        )
    no_urls = re.sub(r"https?://\S+", "", line)
    if SHELL_CHAIN_RE.search(no_urls):
        fail(
            "log-noise",
            f"line {lineno}: chained shell commands ('&&'/'||') are forbidden in verdict comments",
        )
    for span_match in re.finditer(r"`([^`\n]+)`", line):
        span = span_match.group(1).strip()
        if BACKTICK_CHAIN_RE.search(span):
            fail(
                "log-noise",
                f"line {lineno}: chained command `{span}` is forbidden in verdict comments",
            )
            continue
        if sec != "decision":
            tokens = span.split()
            if CLI_PREFIX_RE.match(span) or (len(tokens) >= 3 and len(FLAG_RE.findall(span)) >= 2):
                fail(
                    "log-noise",
                    f"line {lineno}: raw CLI command `{span}` is forbidden in verdict comments",
                )

HTML_TAG_RE = re.compile(
    r"(?i)^</?(?:details|summary|br|hr|img|video|source|a|b|i|em|strong|sub|sup|kbd|"
    r"p|div|span|table|thead|tbody|tr|th|td|pre|code|ul|ol|li|blockquote|h[1-6])"
    r"(?:\s[^<>]*)?/?>$"
)
BOILERPLATE_PHRASES = (
    "delete unless rebase carry-forward",
    "delete the lines below when passing",
    "or skipped reason",
    "PASS|PASS+NOTES|FAIL",
    "PASS | static/tests FAIL",
)

for idx, line in enumerate(lines):
    lineno = idx + 1
    lower = line.lower()
    for phrase in BOILERPLATE_PHRASES:
        if phrase.lower() in lower:
            fail("placeholder", f"line {lineno}: unremoved template boilerplate {phrase!r}")
    stripped_comments = re.sub(r"<!--.*?-->", "", line)
    for m in re.finditer(r"(?<![A-Za-z0-9_])<(\.\.\.|[A-Za-z0-9][^<>\n]{0,120})>", stripped_comments):
        whole = m.group(0)
        inner = m.group(1)
        if HTML_TAG_RE.match(whole):
            continue
        if re.match(r"(?i)^https?://", inner):
            continue
        if re.match(r"^[^@\s]+@[^@\s]+\.[^@\s]+$", inner):
            continue
        fail("placeholder", f"line {lineno}: unreplaced template placeholder {whole!r}")


def strip_reason(text_val: str) -> str:
    cleaned = text_val.strip().strip("`").strip()
    cleaned = re.sub(r"^[\s—–:()\-]+", "", cleaned)
    cleaned = re.sub(r"[\s)]+$", "", cleaned)
    return cleaned.strip()


def mask_code_and_links(text_val: str) -> str:
    masked = mask_inline_code(text_val)
    return re.sub(
        r"!?\[[^\]\n]*\]\([^)\n]*\)",
        lambda m: "\x00" * len(m.group(0)),
        masked,
    )


if "runtime" in sections:
    runtime_fields: dict[str, dict[str, object]] = {}
    active_key: str | None = None
    active_indent = 0
    field_re = re.compile(
        r"^\s*-\s+(?:\*\*(Execution|Tested|Not Covered(?:\s*\(Gaps\))?|Visuals):?\*\*:?|"
        r"(Execution|Tested|Not Covered(?:\s*\(Gaps\))?|Visuals):)\s*(.*)$",
        re.IGNORECASE,
    )
    runtime_bullet_re = re.compile(r"^[ \t]*(?:[-*+]|\d+[.)])(?:[ \t]+(.*)|[ \t]*)$")
    for _lineno, line in sections["runtime"]:
        if not line.strip():
            active_key = None
            continue
        indent = len(line[: len(line) - len(line.lstrip(" \t"))].expandtabs(4))
        fm = field_re.match(line) if (active_key is None or indent <= active_indent) else None
        if fm:
            raw_key = (fm.group(1) or fm.group(2)).lower()
            key = "gaps" if raw_key.startswith("not covered") else raw_key
            runtime_fields[key] = {"inline": fm.group(3).strip(), "items": []}
            active_key = key
            active_indent = indent
            continue
        bullet_match = runtime_bullet_re.match(line)
        if bullet_match:
            if active_key is not None and indent > active_indent:
                child_text = (bullet_match.group(1) or "").strip()
                items = runtime_fields[active_key]["items"]
                assert isinstance(items, list)
                items.append(child_text)
            else:
                active_key = None
        elif active_key is not None and indent > active_indent:
            items = runtime_fields[active_key]["items"]
            assert isinstance(items, list)
            if items:
                items[-1] = (items[-1] + " " + line.strip()).strip()
            else:
                inline_val = str(runtime_fields[active_key]["inline"])
                runtime_fields[active_key]["inline"] = (inline_val + " " + line.strip()).strip()
        else:
            active_key = None

    def runtime_field_entries(key: str) -> list[str]:
        entry = runtime_fields.get(key)
        if not entry:
            return []
        vals: list[str] = []
        inline_val = str(entry["inline"])
        if inline_val:
            vals.append(inline_val)
        items = entry["items"]
        assert isinstance(items, list)
        vals.extend(str(item) for item in items)
        return vals

    def runtime_field_joined(key: str) -> str:
        return " ".join(v for v in runtime_field_entries(key) if v).strip()

    exec_raw = runtime_field_joined("execution")
    mode: str | None = None
    if not exec_raw:
        fail("runtime-execution", "missing '- Execution:' field in '### Runtime Evidence'")
    else:
        exec_norm = exec_raw.lstrip("`").strip()
        mode_match = re.match(
            r"^(independent|rebase-carry-forward|not-applicable|blocked)(?:`(?=\s|$|[(:—–])|(?=\s|$|[(:—–]))(.*)$",
            exec_norm,
            re.IGNORECASE,
        )
        if not mode_match:
            fail(
                "runtime-execution",
                f"invalid Execution value {exec_raw!r}; expected independent, rebase-carry-forward, not-applicable (<reason>), or blocked (<reason>)",
            )
        else:
            mode = mode_match.group(1).lower()
            rest = mode_match.group(2)
            if mode == "not-applicable":
                if not strip_reason(rest):
                    fail("runtime-execution", "Execution 'not-applicable' requires a non-empty reason")
            elif mode == "blocked":
                if not strip_reason(rest):
                    fail("runtime-execution", "Execution 'blocked' requires a non-empty reason")
                if verdict in ("PASS", "PASS+NOTES"):
                    fail(
                        "runtime-execution",
                        f"cannot issue '[VERDICT: {verdict}]' when runtime Execution is 'blocked'",
                    )
            elif mode == "rebase-carry-forward":
                if not has_rebase_of:
                    fail(
                        "runtime-execution",
                        "Execution 'rebase-carry-forward' requires a valid '- rebase_of: `<sha>`' header line",
                    )

    if mode == "independent":
        na_prefix_re = re.compile(r"(?i)^`?n/?a`?(?:\b|$)(.*)$")
        label_colon_re = re.compile(r"(?::(?=\s|$)|：)\s*")

        tested_entries = runtime_field_entries("tested")
        if not tested_entries:
            fail(
                "runtime-evidence",
                "Execution 'independent' requires non-empty '- Tested:' in '### Runtime Evidence'",
            )
        else:
            tested_ok = True
            for item in tested_entries:
                if is_empty_or_stub(item):
                    fail(
                        "runtime-evidence",
                        f"'- Tested:' cannot be empty or bare stub ({item!r}) when Execution is 'independent'",
                    )
                    tested_ok = False
                    break
                if na_prefix_re.match(item):
                    fail(
                        "runtime-evidence",
                        "'- Tested:' cannot be N/A when Execution is 'independent'",
                    )
                    tested_ok = False
                    break
            if tested_ok:
                tested_no_urls = re.sub(r"https?://\S+", "", runtime_field_joined("tested")).strip()
                if len(tested_no_urls) > 500:
                    fail(
                        "runtime-evidence",
                        f"'- Tested:' is too long ({len(tested_no_urls)} chars > 500); summarize scenario counts and key metrics for humans and move granular entity lists to the Coordinator handoff receipt",
                    )

        gaps_entries = runtime_field_entries("gaps")
        if not gaps_entries:
            fail(
                "runtime-evidence",
                "Execution 'independent' requires non-empty '- Not Covered (Gaps):' in '### Runtime Evidence'",
            )
        else:
            for item in gaps_entries:
                if is_blank_or_placeholder_stub(item):
                    fail(
                        "runtime-evidence",
                        f"'- Not Covered (Gaps):' cannot be empty or bare stub ({item!r}) when Execution is 'independent'",
                    )
                    break

        visuals_entry = runtime_fields.get("visuals")
        visuals_inline = str(visuals_entry["inline"]) if visuals_entry else ""
        visuals_items = [str(item) for item in visuals_entry["items"]] if visuals_entry else []
        visuals_entries = runtime_field_entries("visuals")
        if not visuals_entries:
            fail(
                "runtime-evidence",
                "Execution 'independent' requires non-empty '- Visuals:' in '### Runtime Evidence'",
            )
        else:
            for idx_v, item in enumerate(visuals_entries):
                is_intro_with_children = idx_v == 0 and bool(visuals_inline) and bool(visuals_items)
                if is_empty_or_stub(item):
                    fail(
                        "runtime-evidence",
                        f"'- Visuals:' cannot be empty or bare stub ({item!r}) when Execution is 'independent'",
                    )
                    break
                na_match = na_prefix_re.match(item)
                if na_match:
                    if is_empty_or_stub(strip_reason(na_match.group(1))):
                        fail(
                            "runtime-evidence",
                            "'- Visuals: N/A' must include a concrete reason (e.g. 'N/A — pure CLI output')",
                        )
                        break
                    continue
                label_match = label_colon_re.search(mask_code_and_links(item))
                if label_match:
                    label_val = item[label_match.end() :].strip()
                    if not label_val and is_intro_with_children:
                        continue
                    if is_empty_or_stub(label_val):
                        fail(
                            "runtime-evidence",
                            f"'- Visuals:' cannot be empty or bare stub ({label_val!r}) when Execution is 'independent'",
                        )
                        break
                    label_na = na_prefix_re.match(label_val)
                    if label_na and is_empty_or_stub(strip_reason(label_na.group(1))):
                        fail(
                            "runtime-evidence",
                            "'- Visuals: N/A' must include a concrete reason (e.g. 'N/A — pure CLI output')",
                        )
                        break


def build_severity_prefix_re(keyword_pat: str) -> re.Pattern[str]:
    em = r"(?:\*{1,2}|_{1,2})"
    paren = r"(?:\s*(?:\([^)\n]*\)|（[^）\n]*）))"
    colon_sep = r"(?:\s*[:：]\s*" + em + r"?|" + em + r"\s*[:：])"
    dash_sep = r"(?:" + em + r"?\s+(?:—|–|-)(?:\s+|$))"
    plain_branch = (
        em
        + r"?"
        + keyword_pat
        + em
        + r"?"
        + paren
        + r"?"
        + r"(?:"
        + colon_sep
        + r"|"
        + dash_sep
        + r")"
    )
    bracket_token = r"(?:\[" + keyword_pat + r"\](?!\()|【" + keyword_pat + r"】)"
    bracket_branch = (
        em
        + r"?"
        + bracket_token
        + em
        + r"?"
        + r"(?:"
        + paren
        + r"?(?:"
        + colon_sep
        + r"|"
        + dash_sep
        + r")|\s+|$)"
    )
    return re.compile(r"^(?:" + plain_branch + r"|" + bracket_branch + r")[ \t]*", re.IGNORECASE)


BLOCKING_PREFIX_RE = build_severity_prefix_re(r"blocking")
NON_BLOCKING_PREFIX_RE = build_severity_prefix_re(r"non[-\s]blocking")
LIST_MARKER_RE = re.compile(r"^[ \t]*(?:[-*+]|\d+[.)])[ \t]+(.*)$")
FOLLOWUP_LABEL_RE = re.compile(
    r"(?i)(?<![A-Za-z0-9_])follow-up(?:\*{1,2}|_{1,2})?\s*[:：](?:\*{1,2}|_{1,2})?"
)
FOLLOWUP_REF_RE = re.compile(
    r"(?:(?<![A-Za-z0-9_])#\d+\b|[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+#\d+\b|https?://\S+|\b[A-Z][A-Z0-9]+-\d+\b)"
)
FOLLOWUP_DELIM_RE = re.compile(r"[)）;；\n]|\.\s|。")


def match_severity_prefix(text_line: str) -> tuple[str, int] | None:
    masked = mask_inline_code(text_line)
    m = NON_BLOCKING_PREFIX_RE.match(masked)
    if m:
        return ("non-blocking", m.end())
    m = BLOCKING_PREFIX_RE.match(masked)
    if m:
        return ("blocking", m.end())
    return None


def has_valid_followup(item_text: str) -> bool:
    parts = split_inline_code(item_text)
    for idx, (is_code, chunk) in enumerate(parts):
        if is_code:
            continue
        for match in FOLLOWUP_LABEL_RE.finditer(chunk):
            tail = chunk[match.end() :]
            delim = FOLLOWUP_DELIM_RE.search(tail)
            if delim:
                if FOLLOWUP_REF_RE.search(tail[: delim.start()]):
                    return True
                continue
            if FOLLOWUP_REF_RE.search(tail):
                return True
            for next_is_code, next_chunk in parts[idx + 1 :]:
                if next_is_code:
                    if FOLLOWUP_REF_RE.search(next_chunk.strip("`").strip()):
                        return True
                    continue
                next_delim = FOLLOWUP_DELIM_RE.search(next_chunk)
                segment = next_chunk[: next_delim.start()] if next_delim else next_chunk
                if FOLLOWUP_REF_RE.search(segment):
                    return True
                if next_delim:
                    break
    return False


def extract_finding_items(section_lines: list[tuple[int, str]]) -> list[tuple[int, str]]:
    items: list[tuple[int, int, str]] = []
    for lineno, line in section_lines:
        if in_fence_by_line[lineno - 1]:
            continue
        if not line.strip():
            continue
        indent = len(line[: len(line) - len(line.lstrip(" \t"))].expandtabs(4))
        bullet_match = LIST_MARKER_RE.match(line)
        if bullet_match:
            bullet_body = bullet_match.group(1).strip()
            if match_severity_prefix(bullet_body) is not None:
                items.append((lineno, indent, bullet_body))
            elif items and indent > items[-1][1]:
                prev_lineno, prev_indent, prev_text = items[-1]
                items[-1] = (prev_lineno, prev_indent, prev_text + "\n" + bullet_body)
            else:
                items.append((lineno, indent, bullet_body))
            continue
        stripped_line = line.strip()
        if match_severity_prefix(stripped_line) is not None:
            items.append((lineno, indent, stripped_line))
            continue
        if items:
            prev_lineno, prev_indent, prev_text = items[-1]
            items[-1] = (prev_lineno, prev_indent, prev_text + "\n" + stripped_line)
        else:
            items.append((lineno, indent, stripped_line))
    return [(lineno, text) for lineno, _indent, text in items]


if "findings" in sections:
    finding_items = extract_finding_items(sections.get("findings", []))

    blocking_lines: list[int] = []
    valid_blocking_lines: list[int] = []
    non_blocking_items: list[tuple[int, str, bool]] = []

    for lineno, item_text in finding_items:
        first_line = item_text.split("\n", 1)[0]
        sev = match_severity_prefix(first_line)
        if sev is None:
            continue
        kind, body_start = sev
        raw_body = item_text[body_start:].strip()
        if kind == "non-blocking":
            if is_empty_or_stub(raw_body):
                fail(
                    "findings",
                    f"line {lineno}: Non-blocking finding cannot be empty or bare stub ({raw_body!r})",
                )
                non_blocking_items.append((lineno, raw_body, False))
            else:
                non_blocking_items.append((lineno, raw_body, True))
        else:
            blocking_lines.append(lineno)
            if is_empty_or_stub(raw_body):
                fail(
                    "findings",
                    f"line {lineno}: Blocking finding cannot be empty or bare stub ({raw_body!r})",
                )
            else:
                valid_blocking_lines.append(lineno)

    if verdict in ("PASS", "PASS+NOTES") and blocking_lines:
        line_list = ", ".join(str(n) for n in blocking_lines)
        fail(
            "findings",
            f"cannot issue '[VERDICT: {verdict}]' when '### Findings / Follow-ups' contains Blocking finding(s) (line {line_list}); use '[VERDICT: FAIL]'",
        )

    if verdict == "FAIL" and not valid_blocking_lines:
        fail(
            "findings",
            "'[VERDICT: FAIL]' requires at least one non-empty Blocking finding in '### Findings / Follow-ups' (cannot be empty or 'None.')",
        )

    if verdict == "PASS" and non_blocking_items:
        line_list = ", ".join(str(n) for n, _, _ in non_blocking_items)
        fail(
            "findings",
            f"cannot issue '[VERDICT: PASS]' when '### Findings / Follow-ups' contains Non-blocking finding(s) (line {line_list}); use '[VERDICT: PASS+NOTES]'",
        )

    if verdict == "PASS+NOTES":
        valid_non_blocking = [(n, body) for n, body, ok in non_blocking_items if ok]
        if not valid_non_blocking:
            fail(
                "findings",
                "'[VERDICT: PASS+NOTES]' requires at least one Non-blocking finding in '### Findings / Follow-ups' (or use '[VERDICT: PASS]')",
            )
        else:
            for lineno, raw_body in valid_non_blocking:
                if not has_valid_followup(raw_body):
                    fail(
                        "findings",
                        f"line {lineno}: Non-blocking finding under '[VERDICT: PASS+NOTES]' requires a valid 'follow-up:' issue reference (e.g. 'follow-up: `#123`')",
                    )

if errors:
    for err in errors:
        print(err, file=sys.stderr)
    sys.exit(1)

if len(sys.argv) > 2:
    import subprocess
    cmd = ["gh", "pr", "comment", *sys.argv[2:]]
    sys.exit(subprocess.run(cmd, input=raw.encode()).returncode)
print(f"[OK] {path}")
PY
)"

python3 -c "$py_code" "$input_path" "${post[@]}"
