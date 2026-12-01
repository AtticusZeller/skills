#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.10"
# ///
"""List recent agent session transcripts that ran in one working directory.

Prints tab-separated lines, newest first:

    <modified, UTC ISO-8601>\t<harness>\t<path>

Only the session's own metadata decides the directory: the Codex `session_meta` header's
`payload.cwd`, the Pi `session` header's `cwd`, for Claude Code the top-level `cwd` of the
first record that carries a `sessionId`, and for Antigravity the `workspace_uris` in
`conversation_summaries.db` (falling back to `history.jsonl` for conversations absent from
the database). A `cwd` nested anywhere else is ignored.

Roots can be overridden with CLAUDE_PROJECTS_DIR, CODEX_SESSIONS_DIR, PI_SESSIONS_DIR and
ANTIGRAVITY_DIR.
"""

from __future__ import annotations

import argparse
import contextlib
import json
import os
import sqlite3
import sys
import time
import urllib.parse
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


def normalize_cwd(raw: object) -> str | None:
    if isinstance(raw, str) and raw:
        return os.path.normpath(raw)
    return None


def codex_cwd(path: Path) -> str | None:
    record = first_record(path)
    if record and record.get("type") == "session_meta" and isinstance(record.get("payload"), dict):
        return normalize_cwd(record["payload"].get("cwd"))
    return None


def pi_cwd(path: Path) -> str | None:
    record = first_record(path)
    if record and record.get("type") == "session":
        return normalize_cwd(record.get("cwd"))
    return None


def claude_cwd(path: Path) -> str | None:
    for index, record in enumerate(records(path)):
        if index >= CLAUDE_SCAN_RECORDS:
            return None
        cwd = normalize_cwd(record.get("cwd"))
        if cwd is not None and isinstance(record.get("sessionId"), str):
            return cwd
    return None


def decode_file_uri(uri: str) -> str | None:
    parsed = urllib.parse.urlparse(uri)
    if parsed.scheme != "file" or parsed.netloc not in ("", "localhost") or not parsed.path:
        return None
    return normalize_cwd(urllib.parse.unquote(parsed.path))


def valid_conversation_id(raw: object) -> str | None:
    if (
        not isinstance(raw, str)
        or not raw
        or raw in (".", "..")
        or "/" in raw
        or "\\" in raw
        or "\x00" in raw
    ):
        return None
    return raw


def antigravity_transcript(root: Path, conversation_id: str) -> Path | None:
    path = root / "brain" / conversation_id / ".system_generated" / "logs" / "transcript.jsonl"
    return path if path.is_file() else None


def antigravity_sessions(root: Path, wanted: set[str]) -> Iterator[Path]:
    if not root.is_dir():
        return
    seen_paths: set[Path] = set()
    seen_db_ids: set[str] = set()

    db = root / "conversation_summaries.db"
    if db.is_file():
        try:
            uri = db.resolve().as_uri() + "?mode=ro"
            with contextlib.closing(sqlite3.connect(uri, uri=True, timeout=1.0)) as conn:
                rows = conn.execute("SELECT conversation_id, workspace_uris FROM conversation_summaries")
                for raw_cid, raw_uris in rows:
                    cid = valid_conversation_id(raw_cid)
                    if cid is None or not isinstance(raw_uris, str):
                        continue
                    try:
                        uris = json.loads(raw_uris)
                    except json.JSONDecodeError:
                        continue
                    if not isinstance(uris, list) or not uris:
                        continue
                    seen_db_ids.add(cid)
                    if not any(isinstance(item, str) and decode_file_uri(item) in wanted for item in uris):
                        continue
                    transcript = antigravity_transcript(root, cid)
                    if transcript is not None:
                        key = transcript.resolve()
                        if key not in seen_paths:
                            seen_paths.add(key)
                            yield transcript
        except sqlite3.Error:
            pass

    history = root / "history.jsonl"
    if history.is_file():
        for record in records(history):
            cid = valid_conversation_id(record.get("conversationId"))
            if cid is None or cid in seen_db_ids:
                continue
            if normalize_cwd(record.get("workspace")) not in wanted:
                continue
            transcript = antigravity_transcript(root, cid)
            if transcript is not None:
                key = transcript.resolve()
                if key not in seen_paths:
                    seen_paths.add(key)
                    yield transcript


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

    antigravity_root = Path(os.environ.get("ANTIGRAVITY_DIR", home / ".gemini/antigravity-cli"))
    for path in antigravity_sessions(antigravity_root, wanted):
        mtime = path.stat().st_mtime
        if mtime >= cutoff:
            found.append((mtime, "antigravity", path))

    found.sort(key=lambda item: item[0], reverse=True)
    for mtime, harness, path in found[: args.limit]:
        stamp = datetime.fromtimestamp(mtime, tz=timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
        print(f"{stamp}\t{harness}\t{path}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
