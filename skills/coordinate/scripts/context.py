from __future__ import annotations

import json
import re
import sys
from collections import deque
from pathlib import Path

COORDINATE_ROOT = Path(__file__).resolve().parents[1]
PLAYBOOKS = COORDINATE_ROOT / "playbooks"
WORKER = COORDINATE_ROOT / "references/worker.md"
SKILL_NAME = re.compile(r"[a-z][a-z0-9]*(?:-[a-z0-9]+)*")
REFERENCE = re.compile(rf"references/{SKILL_NAME.pattern}\.md")


def die(message: str, code: int = 2) -> None:
    print(f"[ERROR] {message}", file=sys.stderr)
    sys.exit(code)


def read_source(source: Path) -> tuple[str, str]:
    try:
        body = source.read_text(encoding="utf-8")
    except (OSError, UnicodeError) as err:
        die(f"cannot load required instructions {source}: {err}")
    header = ""
    if body.startswith("---\n"):
        header, end, body = body[4:].partition("\n---\n")
        if not end:
            die(f"unterminated frontmatter: {source}")
    if not body.strip():
        die(f"empty required instructions: {source}")
    return header, body


def declared(source: Path, header: str, field: str, role: str | None = None) -> list[str]:
    keys = [field, f"{field}-{role}"] if role else [field]
    values = {}
    in_metadata = False
    previous = False
    for line in header.splitlines():
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        if previous and line.startswith("   "):
            die(f"invalid {field} in {source}: expected a single line")
        previous = False
        if not line.startswith(" "):
            in_metadata = line.rstrip() == "metadata:"
            continue
        raw, sep, value = line.partition(":")
        key = raw.strip()
        if not in_metadata or key not in keys:
            continue
        if not sep or raw != "  " + key or key in values or not value.strip():
            die(f"invalid {field} declaration in {source}: {line.strip()}")
        values[key] = value.split()
        previous = True
    return [item for key in keys for item in values.get(key, [])]


def worker_sources(playbook: str, role: str) -> list[Path]:
    path = PLAYBOOKS / f"{playbook}.md"
    header, _ = read_source(path)
    roots = declared(path, header, "sources", role)
    if not roots:
        die(f"missing sources in {path} for {role}")
    files = [WORKER]
    for name in roots:
        if name == ".":
            files.append(path)
        elif SKILL_NAME.fullmatch(name):
            files.append(COORDINATE_ROOT.parent / name / "SKILL.md")
        else:
            die(f"invalid sources in {path}: {name!r}")
    return list(dict.fromkeys(files))


def context_blocks(files: list[Path], role: str) -> list[str]:
    root = COORDINATE_ROOT.parent
    manifest = root.parent / "manifests/skills.json"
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
        header, body = read_source(source)
        blocks.append(f"### Source: {source}\n{body}")
        if source.name == "SKILL.md":
            for name in declared(source, header, "sources"):
                path = source.parent / name
                if (
                    not REFERENCE.fullmatch(name)
                    or path.resolve().parent != source.parent.resolve() / "references"
                ):
                    die(f"invalid sources in {source}: {name!r}")
                pending.append(path)
        elif source != WORKER and source.parent != PLAYBOOKS:
            continue
        scoped = role if source.parent == PLAYBOOKS else None
        for name in declared(source, header, "requires", scoped):
            if not SKILL_NAME.fullmatch(name):
                die(f"invalid requires in {source}: {name!r}")
            directory = Path.home() / ".agents/skills" if name in external else root
            pending.append(directory / name / "SKILL.md")
    return blocks
