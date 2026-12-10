#!/usr/bin/env -S uv run --script --quiet
# /// script
# requires-python = ">=3.10"
# dependencies = []
# ///
import argparse
import json
import re
import subprocess
import sys
from pathlib import Path

SECTIONS = [
    ("goal", "Goal & Problem", r"Goal"),
    ("modules", "Modules & Interfaces", r"Modules"),
    ("verification", "Expected Verification Evidence", r"(?:Expected\s+)?Verification"),
    ("open_questions", "Open Questions", r"Open\s+Questions"),
]


def die(msg: str) -> None:
    print(f"[ERROR] {msg}", file=sys.stderr)
    sys.exit(1)


def gh(*args: str, check: bool = True) -> str:
    res = subprocess.run(["gh", *args], text=True, capture_output=True)
    if check and res.returncode != 0:
        die((res.stderr or res.stdout).strip() or f"gh {' '.join(args)} failed")
    return res.stdout.strip()


def read_text(val: str) -> str:
    if val.startswith("@"):
        path = Path(val[1:])
        if not path.is_file():
            die(f"cannot read file: {path}")
        return path.read_text(encoding="utf-8").strip()
    return val.strip()


def format_title(raw_title: str, topic: str | None = None) -> str:
    rest = raw_title.strip()
    derived = ""
    if m := re.match(r"(?i)^\[\s*rfc(?:\s*/\s*([^\[\]]+?))?\s*\](?:\s+|$)(.*)$", rest):
        derived, rest = (m.group(1) or "").strip(), m.group(2).strip()
    if not derived and (m := re.match(r"^\[\s*([^\[\]]+?)\s*\](?:\s+|$)(.*)$", rest)):
        derived, rest = m.group(1).strip(), m.group(2).strip()
    if not rest:
        die("title must include a non-empty summary after the [RFC] prefix")
    if topic is not None:
        cleaned = topic.strip("[] ").strip()
        if not cleaned or "[" in cleaned or "]" in cleaned:
            die("invalid --topic value")
        final_topic = "" if cleaned.lower() == "rfc" else cleaned
    else:
        final_topic = derived
    return f"[RFC / {final_topic}] {rest}" if final_topic else f"[RFC] {rest}"


def render_body(values: dict[str, str]) -> str:
    blocks = [f"## {heading}\n\n{values[key]}" for key, heading, _ in SECTIONS if values.get(key)]
    return "\n\n".join(blocks) + "\n"


def validate_body_file(path_str: str) -> str:
    path = Path(path_str)
    if not path.is_file():
        die(f"cannot read body file: {path}")
    text = path.read_text(encoding="utf-8")
    missing = [
        heading
        for _, heading, head_pat in SECTIONS[:3]
        if not re.search(rf"(?im)^##\s+{head_pat}\b", text)
    ]
    if missing:
        die(f"body file missing required section(s): {', '.join(missing)}")
    return text


def patch_body(existing: str, updates: dict[str, str]) -> str:
    body = existing.replace("\r\n", "\n").strip()
    for key, heading, head_pat in SECTIONS:
        if key not in updates:
            continue
        val = updates[key]
        pat = re.compile(rf"(?im)^##\s+{head_pat}[^\n]*\n.*?(?=\n##\s|\Z)", re.S)
        replacement = f"## {heading}\n\n{val}" if val else ""
        if pat.search(body):
            body = pat.sub(lambda _: replacement, body, count=1).strip()
        elif replacement:
            body = f"{body}\n\n{replacement}".strip()
    return re.sub(r"\n{3,}", "\n\n", body) + "\n"


def find_rfc_label(repo: str) -> str:
    out = gh("label", "list", "-R", repo, "--search", "rfc", "--limit", "100", "--json", "name", check=False)
    for item in json.loads(out or "[]"):
        if (name := (item.get("name") or "").strip()).lower() == "rfc":
            return name
    return ""


def add_common_args(p: argparse.ArgumentParser) -> None:
    p.add_argument("--repo")
    p.add_argument("--topic")
    p.add_argument("--goal", help="Goal & problem text or @file")
    p.add_argument("--modules", help="Modules & interfaces text or @file")
    p.add_argument("--verification", help="Expected verification evidence (or N/A) or @file")
    p.add_argument("--open-questions", help="Optional open choices (pass '' on edit to drop) or @file")
    p.add_argument("--body-file", help="Markdown file containing the 3 required RFC sections")
    p.add_argument("--dry-run", action="store_true")


def main() -> None:
    p = argparse.ArgumentParser(prog="rfc-issue.py", description="Create or update a GitHub RFC issue.")
    sub = p.add_subparsers(dest="cmd", required=True)
    c = sub.add_parser("create")
    c.add_argument("--title", required=True)
    add_common_args(c)
    e = sub.add_parser("edit")
    e.add_argument("issue", type=int)
    e.add_argument("--title")
    add_common_args(e)
    args = p.parse_args()

    section_updates = {
        key: read_text(getattr(args, key))
        for key, _, _ in SECTIONS
        if getattr(args, key) is not None
    }
    if args.body_file and section_updates:
        die("use either section flags (--goal/--modules/--verification) or --body-file, not both")

    repo = args.repo or gh("repo", "view", "--json", "nameWithOwner", "--jq", ".nameWithOwner")

    if args.cmd == "create":
        title = format_title(args.title, args.topic)
        if args.body_file:
            body = validate_body_file(args.body_file)
        else:
            missing = [f"--{k}" for k, _, _ in SECTIONS[:3] if not section_updates.get(k)]
            if missing:
                die(f"create requires {', '.join(missing)} (or --body-file)")
            body = render_body(section_updates)
        label = find_rfc_label(repo)
        if args.dry_run:
            print(f"action=create\nrepo={repo}\ntitle={title}\nlabel={label or 'none'}\n---\n{body}", end="")
            return
        cmd = ["issue", "create", "-R", repo, "--title", title, "--body", body]
        if label:
            cmd += ["--label", label]
        print(gh(*cmd))
        return

    data = json.loads(gh("issue", "view", str(args.issue), "-R", repo, "--json", "title,body,labels"))
    cur_title, cur_body = data.get("title") or "", data.get("body") or ""
    title = format_title(args.title or cur_title, args.topic)
    body = None
    if args.body_file:
        body = validate_body_file(args.body_file)
    elif section_updates:
        body = patch_body(cur_body, section_updates)
    has_rfc = any((lbl.get("name") or "").strip().lower() == "rfc" for lbl in (data.get("labels") or []))
    add_label = "" if has_rfc else find_rfc_label(repo)

    cmd = ["issue", "edit", str(args.issue), "-R", repo]
    if title != cur_title:
        cmd += ["--title", title]
    if body is not None:
        cmd += ["--body", body]
    if add_label:
        cmd += ["--add-label", add_label]

    if args.dry_run:
        action = "edit" if len(cmd) > 5 else "noop"
        print(f"action={action}\nrepo={repo}\nissue={args.issue}\ntitle={title}\nlabel={add_label or 'none'}")
        if body is not None:
            print(f"---\n{body}", end="")
        return
    if len(cmd) > 5:
        print(gh(*cmd))


if __name__ == "__main__":
    main()
