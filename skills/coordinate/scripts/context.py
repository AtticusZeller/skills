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
SKILL_NAME = re.compile(r"[a-z][a-z0-9]*(?:-[a-z0-9]+)*")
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


def declared_skills(source: Path, header: str, role: str | None) -> list[str]:
    keys = {"  requires"}
    if role:
        keys.add(f"  requires-{role}")
    names = []
    in_metadata = False
    for line in header.splitlines():
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        if not line.startswith(" "):
            in_metadata = line.rstrip() == "metadata:"
            continue
        key, _, value = line.partition(":")
        if not in_metadata or key not in keys:
            continue
        dependencies = value.split()
        if not dependencies or any(not SKILL_NAME.fullmatch(name) for name in dependencies):
            die(f"invalid {key.strip()} in {source}: {value.strip()!r}")
        names.extend(dependencies)
    return names


def context_blocks(files: list[Path], role: str) -> list[str]:
    root = COORDINATE_ROOT.parent
    manifest = root.parent / "manifests" / "skills.json"
    external = set()
    if manifest.is_file():
        skills = json.loads(manifest.read_text(encoding="utf-8"))["skills"]
        external = {s["name"] for s in skills if s["source"] != "personal"}

    blocks = []
    pending = deque(files)
    seen = set()
    while pending:
        source = pending.popleft()
        if source in seen:
            continue
        seen.add(source)
        try:
            content = source.read_text(encoding="utf-8")
        except (OSError, UnicodeError) as err:
            die(f"cannot load required instructions {source}: {err}")
        header, body = "", content
        if content.startswith("---\n"):
            header, end, body = content[4:].partition("\n---\n")
            if not end:
                die(f"unterminated frontmatter: {source}")
        if not body.strip():
            die(f"empty required instructions: {source}")
        lens = source == LENSES and role in REVIEW_ROLES
        if lens:
            content = review_lens(body.lstrip("\n"), role)
        blocks.append(f"### Source: {source}\n{content}")
        if source == LENSES and not lens:
            continue
        if source == VERIFY:
            pending.append(LENSES)
        scoped = lens or source.parent == COORDINATE_ROOT / "playbooks"
        for name in declared_skills(source, header, role if scoped else None):
            directory = Path.home() / ".agents" / "skills" if name in external else root
            pending.append(directory / name / "SKILL.md")
    return blocks


def main() -> None:
    parser = argparse.ArgumentParser(description="Print the assigned review lens and its dependencies.")
    parser.add_argument("command", choices=["load"])
    parser.add_argument("--role", required=True, choices=REVIEW_ROLES)
    args = parser.parse_args()
    print(*context_blocks([LENSES], args.role), sep="\n")


if __name__ == "__main__":
    main()
