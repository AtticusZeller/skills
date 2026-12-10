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


def die(msg: str) -> None:
    print(f"[ERROR] {msg}", file=sys.stderr)
    sys.exit(1)


def gh(*args: str, check: bool = True) -> str:
    res = subprocess.run(["gh", *args], text=True, capture_output=True)
    if check and res.returncode != 0:
        die((res.stderr or res.stdout).strip() or f"gh {' '.join(args)} failed")
    return res.stdout.strip()


def resolve_repo(repo: str | None) -> str:
    return repo or gh("repo", "view", "--json", "nameWithOwner", "--jq", ".nameWithOwner")


def normalize_title(raw_title: str, raw_topic: str | None = None) -> str:
    rest = raw_title.strip()
    if not rest:
        die("title cannot be empty")
    explicit = None
    if raw_topic is not None:
        explicit = re.sub(r"\s+", " ", raw_topic.strip("[]")).strip()
        if not explicit or "[" in explicit or "]" in explicit:
            die("invalid --topic value")
        if explicit.lower() == "rfc":
            explicit = ""

    derived = ""
    while m := re.match(r"^\[\s*([^\[\]]+?)\s*\](?:\s+|$)(.*)$", rest):
        tag = re.sub(r"\s+", " ", m.group(1)).strip()
        rfc_m = re.match(r"(?i)^rfc(?:\s*/\s*(.+))?$", tag)
        if rfc_m:
            derived = derived or (rfc_m.group(1) or "").strip()
            rest = m.group(2).strip()
            continue
        if not derived:
            derived, rest = tag, m.group(2).strip()
        break

    if not rest:
        die("title must include a non-empty summary after the [RFC] prefix")
    topic = explicit if explicit is not None else derived
    return f"[RFC / {topic}] {rest}" if topic else f"[RFC] {rest}"


def find_rfc_label(repo: str) -> str:
    out = gh("label", "list", "-R", repo, "--search", "rfc", "--limit", "100", "--json", "name", check=False)
    try:
        items = json.loads(out or "[]")
    except json.JSONDecodeError:
        return ""
    for item in items:
        name = (item.get("name") or "").strip()
        if name.lower() == "rfc":
            return name
    return ""


def main() -> None:
    p = argparse.ArgumentParser(
        prog="rfc-issue.py",
        description="Create or edit a GitHub RFC/roadmap/tracking issue with [RFC] title prefix and optional rfc label.",
    )
    sub = p.add_subparsers(dest="cmd", required=True)

    c = sub.add_parser("create", help="Create a new RFC issue")
    c.add_argument("--title", required=True)
    c.add_argument("--topic")
    c.add_argument("--repo")
    c.add_argument("--body-file", required=True)
    c.add_argument("--dry-run", action="store_true")

    e = sub.add_parser("edit", help="Edit and normalize an existing RFC issue")
    e.add_argument("issue", type=int)
    e.add_argument("--repo")
    e.add_argument("--title")
    e.add_argument("--topic")
    e.add_argument("--body-file")
    e.add_argument("--dry-run", action="store_true")

    args = p.parse_args()
    repo = resolve_repo(args.repo)

    if args.cmd == "create":
        title = normalize_title(args.title, args.topic)
        label = find_rfc_label(repo)
        if args.dry_run:
            print(f"action=create\nrepo={repo}\ntitle={title}\nlabel={label or 'none'}")
            return
        cmd = ["issue", "create", "-R", repo, "--title", title, "--body-file", args.body_file]
        if label:
            cmd += ["--label", label]
        print(gh(*cmd))
        return

    data = json.loads(gh("issue", "view", str(args.issue), "-R", repo, "--json", "title,labels"))
    cur_title = data.get("title") or ""
    title = normalize_title(args.title or cur_title, args.topic)
    has_rfc = any((lbl.get("name") or "").strip().lower() == "rfc" for lbl in (data.get("labels") or []))
    add_label = "" if has_rfc else find_rfc_label(repo)

    cmd = ["issue", "edit", str(args.issue), "-R", repo]
    if title != cur_title:
        cmd += ["--title", title]
    if args.body_file:
        cmd += ["--body-file", args.body_file]
    if add_label:
        cmd += ["--add-label", add_label]

    if args.dry_run:
        action = "edit" if len(cmd) > 5 else "noop"
        print(f"action={action}\nrepo={repo}\nissue={args.issue}\ntitle={title}\nlabel={add_label or 'none'}")
        return
    if len(cmd) > 5:
        print(gh(*cmd))


if __name__ == "__main__":
    main()
