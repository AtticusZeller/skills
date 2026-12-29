#!/usr/bin/env python3
from __future__ import annotations

import argparse
import json
import re
from collections import deque
from pathlib import Path

SPECIALISTS = ("architecture", "correctness", "contract")
REVIEW_ROLES = (*SPECIALISTS, "challenger")
SKILL_NAME = re.compile(r"[a-z][a-z0-9]*(?:-[a-z0-9]+)*")


def review_lens(source: Path, body: str, role: str) -> str:
    intro, *sections = body.lstrip("\n").split("\n## ")
    by_title = {section.partition("\n")[0]: section for section in sections}
    selected = [intro]
    for title in (role.capitalize(), "Internal return only"):
        section = by_title.get(title, "")
        if not section.partition("\n")[2].strip():
            raise ValueError(f"missing required section in {source}: {title}")
        selected.append(section)
    return "\n## ".join(selected)


def dependencies(source: Path, header: str, role: str | None) -> list[str]:
    keys = ["requires", f"requires-{role}"] if role else ["requires"]
    values = {}
    in_metadata = False
    previous = False
    for line in header.splitlines():
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        if previous and line.startswith("   "):
            raise ValueError(f"invalid requires in {source}: expected a single line")
        previous = False
        if not line.startswith(" "):
            in_metadata = line.rstrip() == "metadata:"
            continue
        raw, sep, value = line.partition(":")
        key = raw.strip()
        if not in_metadata or key not in keys:
            continue
        items = value.split()
        if (
            not sep
            or raw != "  " + key
            or key in values
            or not items
            or not all(map(SKILL_NAME.fullmatch, items))
        ):
            raise ValueError(f"invalid {key} in {source}: {value.strip()!r}")
        values[key] = items
        previous = True
    return [item for key in keys for item in values.get(key, [])]


def load(role: str) -> list[str]:
    skill = Path(__file__).resolve().parents[1]
    lenses = skill / "references/review-lenses.md"
    root = skill.parent
    manifest = root.parent / "manifests/skills.json"
    external = set()
    if manifest.is_file():
        skills = json.loads(manifest.read_text(encoding="utf-8"))["skills"]
        external = {s["name"] for s in skills if s["source"] != "personal"}

    pending = deque([lenses])
    seen = set()
    blocks = []
    while pending:
        source = pending.popleft()
        if source in seen:
            continue
        seen.add(source)
        header, body = "", source.read_text(encoding="utf-8")
        if body.startswith("---\n"):
            header, end, body = body[4:].partition("\n---\n")
            if not end:
                raise ValueError(f"unterminated frontmatter: {source}")
        if not body.strip():
            raise ValueError(f"empty required instructions: {source}")
        if source == lenses:
            body = review_lens(source, body, role)
        blocks.append(f"### Source: {source}\n{body}")
        for name in dependencies(source, header, role if source == lenses else None):
            directory = Path.home() / ".agents/skills" if name in external else root
            pending.append(directory / name / "SKILL.md")
    return blocks


def main() -> None:
    parser = argparse.ArgumentParser(description="Print the assigned review lens and its dependencies.")
    parser.add_argument("command", choices=["load"])
    parser.add_argument("--role", required=True, choices=REVIEW_ROLES)
    args = parser.parse_args()
    try:
        print(*load(args.role), sep="\n")
    except (OSError, ValueError) as error:
        parser.error(str(error))


if __name__ == "__main__":
    main()
