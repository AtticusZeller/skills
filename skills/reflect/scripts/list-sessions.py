#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.10"
# ///
"""List recent agent session transcripts that ran in one working directory.

Prints tab-separated lines, newest first:

    <modified, UTC ISO-8601>\t<harness>\t<path>

Only the session's own metadata decides the directory: the Codex `session_meta` header's
`payload.cwd`, the Pi `session` header's `cwd`, and for Claude Code the top-level `cwd` of the
first record that carries a `sessionId`. A `cwd` nested anywhere else is ignored.

Roots can be overridden with CLAUDE_PROJECTS_DIR, CODEX_SESSIONS_DIR and PI_SESSIONS_DIR.
"""

from __future__ import annotations

import argparse
import json
import os
import sys
import time
from collections.abc import Callable, Iterator
from datetime import datetime, timezone
from pathlib import Path

CLAUDE_SCAN_RECORDS = 200


def records(path: Path) -> Iterator[dict]:
    with path.open(encoding="utf-8", errors="replace") as handle:
        for line in handle:
            try:
                record = json.loads(line)
            except json.JSONDecodeError:
                continue
            if isinstance(record, dict):
                yield record


def first_record(path: Path) -> dict | None:
    return next(records(path), None)


def codex_cwd(path: Path) -> str | None:
    record = first_record(path)
    if record and record.get("type") == "session_meta" and isinstance(record.get("payload"), dict):
        cwd = record["payload"].get("cwd")
        return cwd if isinstance(cwd, str) else None
    return None


def pi_cwd(path: Path) -> str | None:
    record = first_record(path)
    if record and record.get("type") == "session":
        cwd = record.get("cwd")
        return cwd if isinstance(cwd, str) else None
    return None


def claude_cwd(path: Path) -> str | None:
    for index, record in enumerate(records(path)):
        if index >= CLAUDE_SCAN_RECORDS:
            return None
        cwd = record.get("cwd")
        if isinstance(cwd, str) and isinstance(record.get("sessionId"), str):
            return cwd
    return None


def candidates(root: Path, pattern: str) -> Iterator[Path]:
    if root.is_dir():
        yield from (path for path in root.glob(pattern) if path.is_file())


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--cwd", default=os.getcwd(), help="working directory (default: current)")
    parser.add_argument("--days", type=int, default=14, help="only files modified in the last N days")
    parser.add_argument("--limit", type=int, default=10, help="print at most N sessions")
    args = parser.parse_args()
    if args.days < 0 or args.limit < 0:
        parser.error("--days and --limit must not be negative")
    target = Path(args.cwd)
    if not target.is_dir():
        parser.error(f"no such directory: {args.cwd}")
    wanted = {str(target.absolute()), str(target.resolve())}

    home = Path.home()
    harnesses: list[tuple[str, Path, str, Callable[[Path], str | None]]] = [
        ("claude-code", Path(os.environ.get("CLAUDE_PROJECTS_DIR", home / ".claude/projects")), "*/*.jsonl", claude_cwd),
        ("codex", Path(os.environ.get("CODEX_SESSIONS_DIR", home / ".codex/sessions")), "*/*/*/*.jsonl", codex_cwd),
        ("pi", Path(os.environ.get("PI_SESSIONS_DIR", home / ".pi/agent/sessions")), "*/*.jsonl", pi_cwd),
    ]
    cutoff = time.time() - args.days * 86400
    found: list[tuple[float, str, Path]] = []
    for harness, root, pattern, session_cwd in harnesses:
        for path in candidates(root, pattern):
            mtime = path.stat().st_mtime
            if mtime >= cutoff and session_cwd(path) in wanted:
                found.append((mtime, harness, path))

    found.sort(key=lambda item: item[0], reverse=True)
    for mtime, harness, path in found[: args.limit]:
        stamp = datetime.fromtimestamp(mtime, tz=timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
        print(f"{stamp}\t{harness}\t{path}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
