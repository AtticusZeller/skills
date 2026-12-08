#!/usr/bin/env bash
set -Eeuo pipefail

usage() {
  cat <<'EOF'
Usage: check-verdict.sh <verdict-file>
       check-verdict.sh -
       check-verdict.sh -h | --help

Validate a verify-pr verdict comment before posting with gh pr comment.

Checks enforced:
  - Machine-readable header ([VERDICT: PASS|PASS+NOTES|FAIL], head_sha, patch_id, optional rebase_of)
  - Dual-audience layout: required human summary sections above <details><summary>...</summary>...</details>
  - No fenced code blocks, shell prompts, command chains, or raw CLI dumps above <details>
  - No unreplaced <...> template placeholders or template instruction boilerplate
  - L3 execution gate: PASS/PASS+NOTES cannot use blocked, missing, or invalid Execution;
    rebase-carry-forward requires rebase_of; not-applicable and blocked require a reason
  - Structured L3 evidence: Execution: independent requires non-empty Coverage, Metrics, and Visuals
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

(($# == 1)) || {
  usage >&2
  die_usage "expected exactly one verdict file argument"
}

input_path="$1"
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
    with open(path, encoding="utf-8") as fh:
        raw = fh.read()

text = raw.replace("\r\n", "\n").replace("\r", "\n")
lines = text.split("\n")
errors: list[str] = []


def fail(rule: str, msg: str) -> None:
    errors.append(f"[FAIL] {rule}: {msg}")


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

if not has_head_sha:
    fail("header", "missing valid '- head_sha: `<sha>`' metadata line")
if not has_patch_id:
    fail("header", "missing valid '- patch_id: `<40-hex>`' metadata line")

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


fence_char: str | None = None
fence_len = 0
details_open_lines: list[int] = []
details_depth = 0
details_unmatched_close = False
in_fence_by_line: list[bool] = []
in_details_by_line: list[bool] = []
details_inner_chunks: list[str] = []

for idx, line in enumerate(lines):
    fence_match = re.match(r"^[ \t]*(`{3,}|~{3,})(.*)$", line)
    if fence_match:
        marker, rest = fence_match.group(1), fence_match.group(2)
        if fence_char is None:
            fence_char = marker[0]
            fence_len = len(marker)
            in_fence_by_line.append(True)
            in_details_by_line.append(details_depth > 0)
            continue
        if marker[0] == fence_char and len(marker) >= fence_len and not rest.strip():
            fence_char = None
            fence_len = 0
            in_fence_by_line.append(True)
            in_details_by_line.append(details_depth > 0)
            continue
    is_fenced = fence_char is not None
    in_fence_by_line.append(is_fenced)
    if is_fenced:
        in_details_by_line.append(details_depth > 0)
        continue
    depth_before = details_depth
    stripped_code = strip_inline_code(line)
    tags = list(re.finditer(r"(?i)<(/?)details(?:\s[^<>]*)?>", stripped_code))
    for tag in tags:
        if tag.group(1) == "":
            details_depth += 1
            details_open_lines.append(idx)
        else:
            details_depth -= 1
            if details_depth < 0:
                details_unmatched_close = True
    line_inside_details = depth_before > 0 or details_depth > 0 or bool(tags)
    in_details_by_line.append(line_inside_details)
    if line_inside_details:
        details_inner_chunks.append(stripped_code)

if not details_open_lines:
    fail("layout", "missing collapsible '<details><summary>...</summary>...</details>' audit block")
    top_end = len(lines)
else:
    top_end = details_open_lines[0]
    if details_unmatched_close:
        fail("layout", "unmatched '</details>' closing tag")
    if details_depth != 0:
        fail("layout", "unclosed '<details>' tag (missing matching '</details>')")

top_lines = lines[:top_end]

if details_open_lines:
    details_non_fenced = "\n".join(details_inner_chunks)
    if not re.search(r"(?is)<summary\b[^>]*>\s*\S.*?</summary>", details_non_fenced):
        fail("layout", "missing non-empty '<summary>...</summary>' inside <details>")

sections: dict[str, list[tuple[int, str]]] = {}
section_keys = {
    "summary": re.compile(r"^### Summary \(L1[-–]L5\)$"),
    "l3": re.compile(r"^### Runtime L3 Evidence$"),
    "findings": re.compile(r"^### Findings / Follow-ups$"),
    "l5": re.compile(r"^### Remaining Human L5 Acceptance$"),
}
section_labels = {
    "summary": "### Summary (L1–L5)",
    "l3": "### Runtime L3 Evidence",
    "findings": "### Findings / Follow-ups",
    "l5": "### Remaining Human L5 Acceptance",
}

current_section = "_preamble"
sections[current_section] = []
line_section: dict[int, str] = {}

for idx, line in enumerate(top_lines):
    if in_fence_by_line[idx]:
        line_section[idx] = current_section
        continue
    stripped = line.strip()
    if stripped.startswith("### "):
        matched_key = None
        for key, pat in section_keys.items():
            if pat.match(stripped):
                matched_key = key
                break
        current_section = matched_key if matched_key is not None else f"_other:{stripped}"
        sections.setdefault(current_section, [])
        line_section[idx] = current_section
        continue
    sections.setdefault(current_section, []).append((idx + 1, line))
    line_section[idx] = current_section

for key in ("summary", "l3", "findings", "l5"):
    if key not in sections:
        fail("layout", f"missing required top-fold section '{section_labels[key]}'")

if "summary" in sections:
    found_layers: set[str] = set()
    for lineno, line in sections["summary"]:
        m = re.match(
            r"^\s*-\s+(?:\*\*)?(?:\()?L([1-5])(?:\))?:?(?:\*\*)?(?::|\s)\s*(.*)$",
            line,
        )
        if m:
            layer = f"L{m.group(1)}"
            body = m.group(2).strip()
            if body:
                found_layers.add(layer)
            else:
                fail("layout", f"line {lineno}: empty summary text for {layer}")
    missing_layers = [f"L{n}" for n in range(1, 6) if f"L{n}" not in found_layers]
    if missing_layers:
        fail(
            "layout",
            f"'### Summary (L1–L5)' missing concise verdict lines for: {', '.join(missing_layers)}",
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
    if in_details_by_line[idx]:
        continue
    lineno = idx + 1
    sec = line_section.get(idx, "_preamble")
    if re.match(r"^[ \t]*(?:```|~~~)", line):
        fail(
            "top-fold",
            f"line {lineno}: fenced code blocks are forbidden outside <details>",
        )
        continue
    if re.match(r"^\s*\$\s+\S+", line):
        fail(
            "top-fold",
            f"line {lineno}: shell prompt command line belongs inside <details>",
        )
    no_urls = re.sub(r"https?://\S+", "", line)
    if SHELL_CHAIN_RE.search(no_urls):
        fail(
            "top-fold",
            f"line {lineno}: chained shell commands ('&&'/'||') belong inside <details>",
        )
    for span_match in re.finditer(r"`([^`\n]+)`", line):
        span = span_match.group(1).strip()
        if BACKTICK_CHAIN_RE.search(span):
            fail(
                "top-fold",
                f"line {lineno}: chained command `{span}` belongs inside <details>",
            )
            continue
        if sec != "l5":
            tokens = span.split()
            if CLI_PREFIX_RE.match(span) or (len(tokens) >= 3 and len(FLAG_RE.findall(span)) >= 2):
                fail(
                    "top-fold",
                    f"line {lineno}: raw CLI command `{span}` belongs inside <details>, not above the fold",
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
)

for idx, line in enumerate(lines):
    lineno = idx + 1
    if in_details_by_line[idx] and in_fence_by_line[idx]:
        continue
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


def is_empty_or_stub(val: str) -> bool:
    cleaned = val.strip().strip("`").strip().lower()
    return cleaned in ("", "-", "...", "tbd", "todo", "none", "none.")


if "l3" in sections:
    l3_fields: dict[str, str] = {}
    active_key: str | None = None
    field_re = re.compile(
        r"^\s*-\s+(?:\*\*(Execution|Coverage|Metrics|Visuals):?\*\*:?|(Execution|Coverage|Metrics|Visuals):)\s*(.*)$",
        re.IGNORECASE,
    )
    for _lineno, line in sections["l3"]:
        fm = field_re.match(line)
        if fm:
            key = (fm.group(1) or fm.group(2)).lower()
            l3_fields[key] = fm.group(3).strip()
            active_key = key
        elif active_key is not None and line.strip() and not re.match(r"^\s*-\s+", line):
            l3_fields[active_key] = (l3_fields[active_key] + " " + line.strip()).strip()
        elif re.match(r"^\s*-\s+", line):
            active_key = None

    exec_raw = l3_fields.get("execution", "").strip()
    mode: str | None = None
    if not exec_raw:
        fail("l3-execution", "missing '- Execution:' field in '### Runtime L3 Evidence'")
    else:
        exec_norm = exec_raw.lstrip("`").strip()
        mode_match = re.match(
            r"^(independent|rebase-carry-forward|not-applicable|blocked)(?:`(?=\s|$|[(:—–])|(?=\s|$|[(:—–]))(.*)$",
            exec_norm,
            re.IGNORECASE,
        )
        if not mode_match:
            fail(
                "l3-execution",
                f"invalid Execution value {exec_raw!r}; expected independent, rebase-carry-forward, not-applicable (<reason>), or blocked (<reason>)",
            )
        else:
            mode = mode_match.group(1).lower()
            rest = mode_match.group(2)
            if mode == "not-applicable":
                if not strip_reason(rest):
                    fail("l3-execution", "Execution 'not-applicable' requires a non-empty reason")
            elif mode == "blocked":
                if not strip_reason(rest):
                    fail("l3-execution", "Execution 'blocked' requires a non-empty reason")
                if verdict in ("PASS", "PASS+NOTES"):
                    fail(
                        "l3-execution",
                        f"cannot issue '[VERDICT: {verdict}]' when L3 Execution is 'blocked'",
                    )
            elif mode == "rebase-carry-forward":
                if not has_rebase_of:
                    fail(
                        "l3-execution",
                        "Execution 'rebase-carry-forward' requires a valid '- rebase_of: `<sha>`' header line",
                    )

    if mode == "independent":
        for req_key, label in (
            ("coverage", "Coverage"),
            ("metrics", "Metrics"),
            ("visuals", "Visuals"),
        ):
            val = l3_fields.get(req_key, "").strip()
            if not val:
                fail(
                    "l3-evidence",
                    f"Execution 'independent' requires non-empty '- {label}:' in '### Runtime L3 Evidence'",
                )
                continue
            if is_empty_or_stub(val):
                fail(
                    "l3-evidence",
                    f"'- {label}:' cannot be empty or bare stub ({val!r}) when Execution is 'independent'",
                )
                continue
            na_match = re.match(r"(?i)^`?n/?a`?(?:\b|$)(.*)$", val)
            if na_match:
                if req_key in ("coverage", "metrics"):
                    fail(
                        "l3-evidence",
                        f"'- {label}:' cannot be N/A when Execution is 'independent'",
                    )
                elif not strip_reason(na_match.group(1)):
                    fail(
                        "l3-evidence",
                        "'- Visuals: N/A' must include a concrete reason (e.g. 'N/A — pure CLI output')",
                    )

BLOCKING_PREFIX_RE = re.compile(
    r"^(?:\*{1,2}|_{1,2})?blocking(?:\*{1,2}|_{1,2})?(?:\s*\([^)\n]*\))?"
    r"(?:\s*[:—–-]\s*(?:\*{1,2}|_{1,2})?|\s*(?:\*{1,2}|_{1,2})\s*[:—–-])\s*(.*)$",
    re.IGNORECASE | re.DOTALL,
)
NON_BLOCKING_PREFIX_RE = re.compile(
    r"^(?:\*{1,2}|_{1,2})?non[-\s]blocking(?:\*{1,2}|_{1,2})?(?:\s*\([^)\n]*\))?"
    r"(?:\s*[:—–-]\s*(?:\*{1,2}|_{1,2})?|\s*(?:\*{1,2}|_{1,2})\s*[:—–-])\s*(.*)$",
    re.IGNORECASE | re.DOTALL,
)
FOLLOWUP_LABEL_RE = re.compile(
    r"(?i)\bfollow-up(?:\*{1,2}|_{1,2})?\s*:(?:\*{1,2}|_{1,2})?"
)
FOLLOWUP_REF_RE = re.compile(
    r"(?:(?<![A-Za-z0-9_])#\d+\b|[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+#\d+\b|https?://\S+|\b[A-Z][A-Z0-9]+-\d+\b)"
)


def has_valid_followup(item_text: str) -> bool:
    parts = split_inline_code(item_text)
    for idx, (is_code, chunk) in enumerate(parts):
        if is_code:
            continue
        for match in FOLLOWUP_LABEL_RE.finditer(chunk):
            tail = chunk[match.end() :]
            delim = re.search(r"[);\n]|\.\s", tail)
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
                next_delim = re.search(r"[);\n]|\.\s", next_chunk)
                segment = next_chunk[: next_delim.start()] if next_delim else next_chunk
                if FOLLOWUP_REF_RE.search(segment):
                    return True
                if next_delim:
                    break
    return False


if "findings" in sections:
    finding_items: list[tuple[int, str]] = []
    for lineno, line in sections["findings"]:
        if in_fence_by_line[lineno - 1]:
            continue
        if not line.strip():
            continue
        top_bullet = re.match(r"^[ ]{0,1}(?:[-*]|\d+\.)\s+(.*)$", line)
        if top_bullet:
            finding_items.append((lineno, top_bullet.group(1).strip()))
            continue
        clean_line = strip_inline_code(line.strip())
        if NON_BLOCKING_PREFIX_RE.match(clean_line) or BLOCKING_PREFIX_RE.match(clean_line):
            finding_items.append((lineno, line.strip()))
            continue
        if finding_items:
            prev_lineno, prev_text = finding_items[-1]
            finding_items[-1] = (prev_lineno, prev_text + "\n" + line.strip())
        else:
            finding_items.append((lineno, line.strip()))

    blocking_lines: list[int] = []
    valid_blocking_lines: list[int] = []
    non_blocking_items: list[tuple[int, str, bool]] = []

    for lineno, item_text in finding_items:
        first_line = item_text.split("\n", 1)[0]
        clean_first = strip_inline_code(first_line)
        if NON_BLOCKING_PREFIX_RE.match(clean_first):
            raw_match = NON_BLOCKING_PREFIX_RE.match(item_text)
            raw_body = raw_match.group(1).strip() if raw_match else ""
            if is_empty_or_stub(raw_body):
                fail(
                    "findings",
                    f"line {lineno}: Non-blocking finding cannot be empty or bare stub ({raw_body!r})",
                )
                non_blocking_items.append((lineno, raw_body, False))
            else:
                non_blocking_items.append((lineno, raw_body, True))
        elif BLOCKING_PREFIX_RE.match(clean_first):
            raw_match = BLOCKING_PREFIX_RE.match(item_text)
            raw_body = raw_match.group(1).strip() if raw_match else ""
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

print(f"[OK] {path}")
PY
)"

python3 -c "$py_code" "$input_path"
