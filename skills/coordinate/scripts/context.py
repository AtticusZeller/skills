#!/usr/bin/env python3
from __future__ import annotations

import argparse
import json
import re
import sys
from collections import deque
from pathlib import Path

COORDINATE_ROOT = Path(__file__).resolve().parents[1]
VERIFY = COORDINATE_ROOT.parent / "verify-pr/SKILL.md"
LENSES = VERIFY.parent / "references/review-lenses.md"
REVIEW_ROLES = ("architecture", "correctness", "contract", "challenger")
DISPATCH_ROLES: dict[str, dict[str, tuple[str, ...]]] = {
    "issue-delivery": {
        "plan-issue": ("goal", "constraints"),
        "ship-issue": ("deltas",),
        "verify-pr": ("run", "audit"),
    },
    "issue-free": {role: ("goal", "constraints") for role in ("owner", "verifier", "verify-pr")},
    "refactoring": {
        "scout": ("contract",),
        "owner": ("contract",),
        "verifier": ("contract",),
    },
    "design-first": {
        "rfc-reviewer": (),
    },
}
SKILL_REF = re.compile(r"`/([a-z][a-z0-9-]*)`")
BUILTIN_SLASH_COMMANDS = {"memories"}
ROUTING_SKILLS = {"coordinate", *DISPATCH_ROLES["issue-delivery"]}


def die(message: str, code: int = 2) -> None:
    print(f"[ERROR] {message}", file=sys.stderr)
    sys.exit(code)


def worker_sources(playbook: str, role: str) -> list[Path]:
    if role not in DISPATCH_ROLES[playbook]:
        die(f"--role for {playbook} must be one of {sorted(DISPATCH_ROLES[playbook])}, got: {role!r}")
    files = [COORDINATE_ROOT / "references/worker.md"]
    if playbook == "issue-delivery":
        files.append(COORDINATE_ROOT.parent / role / "SKILL.md")
    else:
        files.append(COORDINATE_ROOT / "playbooks" / f"{playbook}.md")
        if role == "verify-pr" or (playbook, role) == ("refactoring", "verifier"):
            files.append(VERIFY)
    return files


def review_lens(text: str, role: str) -> str:
    intro, *sections = text.split("\n## ")
    by_title = {section.partition("\n")[0]: section for section in sections}
    selected = [intro]
    for title in (role.capitalize(), "Internal return only"):
        section = by_title.get(title, "")
        if not section.partition("\n")[2].strip():
            die(f"missing required section in {LENSES}: {title}")
        selected.append(section)
    return "\n## ".join(selected)


def resolve(files: list[Path], lens: str | None = None) -> dict[Path, str]:
    root = COORDINATE_ROOT.parent
    manifest = root.parent / "manifests" / "skills.json"
    external = set()
    if manifest.is_file():
        skills = json.loads(manifest.read_text(encoding="utf-8"))["skills"]
        external = {s["name"] for s in skills if s["source"] != "personal"}

    sources = {}
    pending = deque(files)
    seen = ROUTING_SKILLS | BUILTIN_SLASH_COMMANDS
    while pending:
        source = pending.popleft()
        try:
            content = source.read_text(encoding="utf-8")
        except (OSError, UnicodeError) as err:
            die(f"cannot load required instructions {source}: {err}")
        if not content.strip():
            die(f"empty required instructions: {source}")
        if source == LENSES and lens:
            content = review_lens(content, lens)
        sources[source] = content
        if source == VERIFY:
            pending.append(LENSES)
        for name in SKILL_REF.findall(content):
            if name not in seen:
                seen.add(name)
                directory = Path.home() / ".agents" / "skills" if name in external else root
                pending.append(directory / name / "SKILL.md")
    return sources


def main() -> None:
    parser = argparse.ArgumentParser(description="Print complete role instructions in source order.")
    parser.add_argument("command", choices=["load"])
    parser.add_argument("--playbook", choices=DISPATCH_ROLES, help="Required for coordinated workers")
    parser.add_argument("--role", required=True, help=f"Worker role or standalone review role: {', '.join(REVIEW_ROLES)}")
    args = parser.parse_args()
    if args.playbook:
        sources = resolve(worker_sources(args.playbook, args.role))
    elif args.role in REVIEW_ROLES:
        sources = resolve([LENSES], lens=args.role)
    else:
        parser.error(f"without --playbook, --role must be one of {', '.join(REVIEW_ROLES)}")
    for path, text in sources.items():
        print(f"### Source: {path}\n{text}")


if __name__ == "__main__":
    main()
