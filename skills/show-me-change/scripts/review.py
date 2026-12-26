#!/usr/bin/env python3
import argparse
import json
import re
import sqlite3
import subprocess
import sys
from contextlib import closing, contextmanager
from datetime import datetime, timezone
from hashlib import sha256
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from ipaddress import IPv4Address, IPv4Network
from itertools import takewhile
from pathlib import Path
from threading import Lock
from time import monotonic
from urllib.parse import parse_qs


def run_bytes(repo, *command):
    result = subprocess.run(command, cwd=repo, check=False, capture_output=True, timeout=60)
    if result.returncode:
        raise RuntimeError(result.stderr.decode(errors="replace").strip() or "命令失败")
    return result.stdout


def run(repo, *command):
    return run_bytes(repo, *command).decode(errors="replace")


def revisions(source):
    repo = source["repo"]
    if source["pr"]:
        pr = json.loads(
            run(repo, "gh", "pr", "view", str(source["pr"]), "--json", "baseRefOid,headRefOid,title,url")
        )
        base, head = pr["baseRefOid"], pr["headRefOid"]
        missing = [
            sha
            for sha in (base, head)
            if subprocess.run(
                ["git", "cat-file", "-e", sha], cwd=repo, check=False, capture_output=True
            ).returncode
        ]
        if missing:
            url = pr["url"].rsplit("/pull/", 1)[0] + ".git"
            run(
                repo,
                "git",
                "-c",
                "credential.helper=",
                "-c",
                "credential.helper=!gh auth git-credential",
                "fetch",
                "--no-tags",
                "--no-write-fetch-head",
                "--no-recurse-submodules",
                url,
                *missing,
            )
        title = source["title"] or pr["title"]
    else:
        base, head = (
            run(repo, "git", "rev-parse", "--verify", "--end-of-options", source[key] + "^{commit}").strip()
            for key in ("base", "head")
        )
        title = source["title"]
    return run(repo, "git", "merge-base", base, head).strip(), head, title


DIFF_OPTIONS = (
    "--no-renames",
    "--no-ext-diff",
    "--no-textconv",
    "--no-color",
    "--no-relative",
)
COMMIT_DIFF_OPTIONS = ("--diff-merges=first-parent", *DIFF_OPTIONS)


def parse_numstat(entries):
    stats = {}
    for entry in entries:
        adds, dels, path = entry.split("\t", 2)
        binary = adds == "-" or dels == "-"
        stats[path] = {
            "additions": 0 if binary else int(adds),
            "deletions": 0 if binary else int(dels),
            "binary": binary,
        }
    return stats


def diff_stats(repo, base, head):
    raw = run(repo, "git", "diff", *DIFF_OPTIONS, "--numstat", "-z", base, head, "--")
    return parse_numstat(entry for entry in raw.split("\0") if entry)


def history(repo, base, head, *, include_stats=False):
    raw = run(
        repo,
        "git",
        "log",
        "--reverse",
        "--topo-order",
        *COMMIT_DIFF_OPTIONS,
        "--no-show-signature",
        "--numstat" if include_stats else "--name-only",
        "-z",
        "--format=%x00%H%x00%an%x00%aI%x00%s",
        f"{base}..{head}",
        "--",
    )
    fields = iter(raw.split("\0"))
    next(fields)
    for sha in fields:
        author, date, subject = next(fields), next(fields), next(fields)
        entries = list(takewhile(bool, fields))
        if entries:
            entries[0] = entries[0].removeprefix("\n")
        commit = {"sha": sha, "subject": subject, "author": author, "date": date}
        if include_stats:
            stats = parse_numstat(entries)
            commit["files"] = list(stats)
            commit["stats"] = stats
        else:
            commit["files"] = entries
        yield commit


def text(value):
    return isinstance(value, str) and bool(value.strip())


def update(state, payload):
    if not isinstance(payload, dict) or not isinstance(payload.get("items"), list):
        raise TypeError("需要包含 head 和 items 的 JSON 对象")
    if payload.get("head") != state["head"]:
        raise ValueError("head 已变化，请重新读取 status")
    files = {c["sha"]: c["files"] for c in state["commits"]}
    items = {item["id"]: item for item in state["items"]}
    pending = {}
    for item in payload["items"]:
        if (
            not isinstance(item, dict)
            or set(item) != {"id", "group", "section", "text", "commits", "files"}
            or not all(text(item[k]) for k in ("id", "group", "section", "text"))
            or not isinstance(item["commits"], list)
            or not item["commits"]
            or not all(text(c) and c in files for c in item["commits"])
            or not isinstance(item["files"], list)
        ):
            raise ValueError("条目字段错误或引用了范围外的提交")
        paths = {path for sha in item["commits"] for path in files[sha]}
        if not all(isinstance(path, str) and path in paths for path in item["files"]):
            raise ValueError("文件不属于所引用的提交")
        if item["id"] in pending:
            raise ValueError(f"条目 ID 重复：{item['id']}")
        pending[item["id"]] = item
    new_items = [row for key, row in pending.items() if key not in items]
    state["items"] = list((items | pending).values())
    if new_items and state["reviewed"]["files"]:
        state["versions"] = versions(state["commits"], state["items"])
        sync_file_reviews(state, new_items)
    return {"head": state["head"], "updated": len(payload["items"])}


def item_version(item, files, *, legacy=False):
    paths = [(path, files.get(path)) for path in item["files"]]
    fields = (
        [item["text"], item["commits"], paths]
        if legacy
        else [item["group"], item["section"], item["text"], item["commits"], paths]
    )
    return sha256(json.dumps(fields).encode()).hexdigest()


def versions(commits, items):
    files = {path: c["sha"] for c in commits for path in c["files"]}
    return {"files": files, "items": {item["id"]: item_version(item, files) for item in items}}


def migrate_versions(record, state):
    if record.get("versioned_topics"):
        return False
    versions = state["versions"]
    stored = record.get("reviewed", {})
    stored_items = stored.get("items", {}) if isinstance(stored, dict) else {}
    stored_partial = stored.get("partial", {}) if isinstance(stored, dict) else {}
    auto = record.get("auto_reviewed", {})
    notes = {}
    for note in state["comments"]:
        if note.get("item") and "file" not in note:
            notes.setdefault(note["item"], []).append(note)
    for item in state["items"]:
        key = item["id"]
        old = item_version(item, versions["files"], legacy=True)
        new = versions["items"][key]
        for marks in (stored_items, auto):
            if marks.get(key) == old:
                marks[key] = new
        entry = stored_partial.get(key)
        if isinstance(entry, dict) and entry.get("version") == old:
            entry["version"] = new
        for note in notes.get(key, ()):
            if note.get("item_version") == old:
                note["item_version"] = new
    record["versioned_topics"] = True
    return True


def set_partial(reviewed, partial):
    if partial:
        reviewed["partial"] = partial
    else:
        reviewed.pop("partial", None)


def record_file_coverage(stored_files, file_cov, path, token, active_touches, in_scope_order, in_scope):
    prior_cov = file_cov.get(path, {})
    prior_list = prior_cov.get("commits", ()) if prior_cov.get("version") == token else ()
    merged_set = set(prior_list) | set(active_touches)
    merged = [sha for sha in prior_list if sha not in in_scope] + [
        sha for sha in in_scope_order if sha in merged_set
    ]
    stored_files[path] = token
    file_cov[path] = {"version": token, "commits": merged}


def project_reviewed(stored, auto_reviewed, file_coverage, state):
    stored_items = stored.get("items", {})
    stored_files = stored.get("files", {})
    stored_partial = stored.get("partial", {})
    commits = state.get("commits")
    if commits is None:
        result = {"items": dict(stored_items), "files": dict(stored_files)}
        if stored_partial:
            result["partial"] = {k: dict(v) for k, v in stored_partial.items()}
        return result
    in_scope_order = [c["sha"] for c in commits]
    ver_items = state["versions"]["items"]
    ver_files = state["versions"]["files"]
    items_by_id = {item["id"]: item for item in state["items"]}
    touches = {}
    for commit in commits:
        for path in commit["files"]:
            touches.setdefault(path, set()).add(commit["sha"])
    eff_files = {}
    for path, sha in stored_files.items():
        cov = file_coverage.get(path)
        if cov and cov.get("version") == sha and sha == ver_files.get(path):
            path_touches = touches.get(path)
            if path_touches and path_touches <= set(cov.get("commits", ())):
                eff_files[path] = sha
        else:
            eff_files[path] = sha
    eff_items = {}
    for key, token in stored_items.items():
        if auto_reviewed.get(key) == token and token == ver_items.get(key):
            item = items_by_id.get(key)
            if item and item["files"] and all(
                p in ver_files and eff_files.get(p) == ver_files[p] for p in item["files"]
            ):
                eff_items[key] = token
        else:
            eff_items[key] = token
    eff_partial = {}
    for key, entry in stored_partial.items():
        item = items_by_id.get(key)
        cur_ver = ver_items.get(key)
        if not item or not cur_ver or eff_items.get(key) == cur_ver or entry.get("version") != cur_ver:
            continue
        active = [sha for sha in in_scope_order if sha in item["commits"]]
        seen = [sha for sha in active if sha in entry.get("commits", ())]
        if not active or not seen:
            continue
        if len(seen) == len(active):
            eff_items[key] = cur_ver
        else:
            eff_partial[key] = {"version": cur_ver, "commits": seen}
    result = {"items": eff_items, "files": eff_files}
    if eff_partial:
        result["partial"] = eff_partial
    return result


def mark_reviewed(state, changes):
    candidates = changes.pop("coverage", {})
    scope = changes.pop("scope", None)
    expected = changes.pop("expected", {})
    if not changes or changes.keys() - {"items", "files"} or not isinstance(candidates, dict):
        raise ValueError("请提供 items 或 files")
    versions = state["versions"]
    in_scope_order = [c["sha"] for c in state["commits"]]
    in_scope = set(in_scope_order)
    if scope is not None and (
        not isinstance(scope, list) or not scope or not all(isinstance(s, str) and s in in_scope for s in scope)
    ):
        raise ValueError("请选择当前范围内的提交")
    if (
        not isinstance(expected, dict)
        or expected.keys() - {"items", "files"}
        or any(not isinstance(v, dict) for v in expected.values())
    ):
        raise ValueError("请提供要撤销的版本")
    for kind, entries in expected.items():
        for key, token in entries.items():
            if not text(token) or versions[kind].get(key) != token:
                raise ValueError("条目或文件不存在，或版本已变化，请刷新")
    stored = state["stored_reviewed"]
    auto = state["auto_reviewed"]
    file_cov = state["file_coverage"]
    before_eff_items = state["reviewed"]["items"]
    before_eff_files = state["reviewed"]["files"]
    items = {i["id"]: i for i in state["items"]}
    partial = dict(stored.get("partial", {}))
    changed_files = set()
    for kind, entries in changes.items():
        if not isinstance(entries, dict):
            raise TypeError("审阅记录需要键值对")
        marks = stored[kind]
        for key, token in entries.items():
            version = versions[kind].get(key)
            supplied = token if token is not None else expected.get(kind, {}).get(key)
            if not version or supplied != version:
                raise ValueError("条目或文件不存在，或版本已变化，请刷新")
            if kind == "files":
                if before_eff_files.get(key) != token:
                    changed_files.add(key)
                if token is None:
                    marks.pop(key, None)
                    file_cov.pop(key, None)
                else:
                    active_touches = [c["sha"] for c in state["commits"] if key in c["files"]]
                    record_file_coverage(marks, file_cov, key, token, active_touches, in_scope_order, in_scope)
            else:
                auto.pop(key, None)
                declared = list(dict.fromkeys(items[key]["commits"]))
                declared_set = set(declared)
                active = in_scope.intersection(declared_set)
                if scope is not None:
                    target = active.intersection(scope)
                    if not target:
                        raise ValueError("条目不在当前筛选范围内")
                else:
                    target = active
                prior = partial.pop(key, {})
                if not active:
                    if token is None:
                        marks.pop(key, None)
                    else:
                        marks[key] = version
                else:
                    covered = (
                        set(declared_set)
                        if marks.get(key) == version and before_eff_items.get(key) == version
                        else set()
                    )
                    if not covered and prior.get("version") == version:
                        covered = declared_set.intersection(prior.get("commits", ()))
                    covered = covered | target if token is not None else covered - target
                    if declared_set <= covered:
                        marks[key] = version
                    else:
                        marks.pop(key, None)
                        if covered:
                            partial[key] = {
                                "version": version,
                                "commits": [sha for sha in declared if sha in covered],
                            }
    set_partial(stored, partial)
    state["reviewed"] = project_reviewed(stored, auto, file_cov, state)
    eff_items = state["reviewed"]["items"]
    stored_files = stored["files"]
    for path, token in candidates.items():
        if not token or versions["files"].get(path) != token:
            raise ValueError("文件版本已变化，请刷新")
        refs = [
            item
            for item in state["items"]
            if path in item["files"] and not in_scope.isdisjoint(item["commits"])
        ]
        if not any(token in item["commits"] and changes.get("items", {}).get(item["id"]) for item in refs):
            raise ValueError("文件不属于本次审阅的版本")
        if all(eff_items.get(item["id"]) == versions["items"][item["id"]] for item in refs):
            active_touches = [c["sha"] for c in state["commits"] if path in c["files"]]
            covered_by_refs = {sha for item in refs for sha in item["commits"] if sha in in_scope}
            if active_touches and all(sha in covered_by_refs for sha in active_touches):
                record_file_coverage(stored_files, file_cov, path, token, active_touches, in_scope_order, in_scope)
    state["reviewed"] = project_reviewed(stored, auto, file_cov, state)
    if changed_files:
        sync_file_reviews(
            state,
            (
                item
                for item in state["items"]
                if item["id"] not in changes.get("items", {}) and not changed_files.isdisjoint(item["files"])
            ),
        )
    return state["reviewed"]


def sync_file_reviews(state, items):
    auto = state["auto_reviewed"]
    stored = state["stored_reviewed"]
    stored_items = stored["items"]
    eff_items = state["reviewed"]["items"]
    current = state["versions"]["files"]
    seen = state["reviewed"]["files"]
    files = {c["sha"]: c["files"] for c in state["commits"]}
    for item in items:
        key = item["id"]
        token = state["versions"]["items"][key]
        if item["files"] and all(
            path in current
            and seen.get(path) == current[path]
            and any(path in files.get(sha, ()) for sha in item["commits"])
            for path in item["files"]
        ):
            if eff_items.get(key) != token:
                stored_items[key] = auto[key] = token
        elif key in auto and stored_items.get(key) == auto.pop(key):
            stored_items.pop(key, None)
    state["reviewed"] = project_reviewed(stored, auto, state["file_coverage"], state)


def refresh_threads(repo, state):
    shas = {c["sha"] for c in state["commits"]}
    items = {i["id"]: i for i in state["items"]}
    tokens = state["versions"]
    migrated = False
    for note in state["comments"]:
        sha, key = note["commit"], note["item"]
        outdated = sha not in shas
        if "file" in note:
            path = note["file"]
            if not outdated and "line" in note and "source_line" not in note:
                try:
                    note.update(source_range(file_diff(repo, state, sha, path), note))
                    migrated = True
                except ValueError:
                    outdated = True
            outdated = outdated or tokens["files"].get(path) != sha
        elif key:
            item = items.get(key)
            if not item or sha not in item["commits"] or note.get("item_text", item["text"]) != item["text"]:
                outdated = True
            else:
                token = tokens["items"][key]
                if "item_version" not in note:
                    note["item_version"] = token
                    migrated = True
                outdated = outdated or note["item_version"] != token
        note["outdated"] = outdated
    return migrated


class Review:
    def __init__(self, repo, slug):
        if not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9._-]{0,127}", slug):
            raise ValueError("无效的 review 名称")
        self.slug = slug
        self.pr_lock = Lock()
        self.cached_range = None
        self.cached_source = None
        common = run(repo, "git", "rev-parse", "--path-format=absolute", "--git-common-dir").rstrip("\n")
        self.path = Path(common) / "show-me-change" / f"{slug}.sqlite3"
        self.repo = run(repo, "git", "rev-parse", "--show-toplevel").rstrip("\n")

    def sync_pr(self, db, refresh):
        def read():
            return json.loads(db.execute("SELECT data FROM review WHERE id=1").fetchone()[0])

        with self.pr_lock:
            before = read()
            source = before["source"]
            if not source["pr"]:
                return
            previous = before.get("last_pr")
            if not refresh and previous and self.cached_source == source and monotonic() < self.expires:
                return
            tip = list(revisions(source))
            with db:
                db.execute("BEGIN IMMEDIATE")
                current = read()
                if current["source"] != source:
                    return
                if current.get("last_pr") == previous and tip != previous:
                    current["last_pr"] = tip
                    db.execute("UPDATE review SET data=? WHERE id=1", (json.dumps(current),))
            self.cached_source = source
            self.expires = monotonic() + 30

    def range_data(self, base, head, *, include_stats=False):
        cached = self.cached_range
        if cached and cached[:2] == (base, head):
            return cached[2:]
        commits = list(history(self.repo, base, head, include_stats=include_stats))
        if not include_stats:
            return commits, None
        stats = diff_stats(self.repo, base, head)
        self.cached_range = base, head, commits, stats
        return commits, stats

    @contextmanager
    def state(self, *, write=False, source=None, local=False, refresh=False, include_stats=False):
        initial = revisions(source) if source else None
        if source:
            self.path.parent.mkdir(mode=0o700, exist_ok=True)
        elif not self.path.is_file() or not self.path.stat().st_size:
            raise ValueError("请先运行 init")
        with closing(sqlite3.connect(self.path, timeout=65)) as db, db:
            if not source and not local:
                self.sync_pr(db, refresh)
            if write:
                db.execute("BEGIN IMMEDIATE")
            if source:
                db.execute("CREATE TABLE IF NOT EXISTS review (id INTEGER PRIMARY KEY, data TEXT)")
            row = db.execute("SELECT data FROM review WHERE id=1").fetchone()
            record = json.loads(row[0]) if row else {"items": [], "comments": []}
            source = source or record["source"]
            comments = record["comments"]
            for note in comments:
                note.setdefault("replies", [])
                note.setdefault("outdated", False)
            stored_reviewed = record.get("reviewed", {"items": {}, "files": {}})
            if isinstance(stored_reviewed.get("partial"), dict) and not stored_reviewed["partial"]:
                stored_reviewed.pop("partial", None)
            file_coverage = record.get("file_coverage", {})
            state = {
                "items": record["items"],
                "comments": comments,
                "reviewed": project_reviewed(stored_reviewed, record.get("auto_reviewed", {}), file_coverage, {}),
            }
            if write:
                state["next_id"] = record.get("next_id", max((c["id"] for c in comments), default=0) + 1)
                state["stored_reviewed"] = stored_reviewed
                state["auto_reviewed"] = record.get("auto_reviewed", {})
                state["file_coverage"] = file_coverage
            if initial and source["pr"]:
                record["last_pr"] = initial
            migrated = False
            try:
                tip = record.get("last_pr") if source["pr"] else initial or revisions(source)
                if tip:
                    base, head, title = tip
                    commits, stats = self.range_data(base, head, include_stats=include_stats)
                    state.update(review=self.slug, title=title, base=base, head=head, commits=commits)
                    if include_stats:
                        state["stats"] = stats
                    state["versions"] = versions(commits, state["items"])
                    migrated = migrate_versions(record, state)
                    state["reviewed"] = project_reviewed(stored_reviewed, record.get("auto_reviewed", {}), file_coverage, state)
                    if refresh_threads(self.repo, state):
                        migrated = True
            except (OSError, RuntimeError, subprocess.TimeoutExpired):
                if not local:
                    raise
            yield state
            if write:
                stored_reviewed = state.pop("stored_reviewed")
                file_coverage = state.pop("file_coverage")
                record.update(
                    source=source,
                    next_id=state.pop("next_id"),
                    items=state["items"],
                    reviewed=stored_reviewed,
                    auto_reviewed=state.pop("auto_reviewed"),
                )
                if file_coverage:
                    record["file_coverage"] = file_coverage
                else:
                    record.pop("file_coverage", None)
                db.execute("REPLACE INTO review VALUES (1, ?)", (json.dumps(record),))
            elif migrated:
                db.execute("UPDATE review SET data=? WHERE id=1 AND data=?", (json.dumps(record), row[0]))


def validate_commit_file(state, sha, path):
    if not any(c["sha"] == sha and path in c["files"] for c in state["commits"]):
        raise ValueError("无效的提交或文件")


def file_diff(repo, state, sha, path):
    validate_commit_file(state, sha, path)
    return run(
        repo,
        "git",
        "--no-literal-pathspecs",
        "show",
        "--format=",
        *COMMIT_DIFF_OPTIONS,
        sha,
        "--",
        f":(literal){path}",
        f":(literal,exclude){path}/",
    )


def file_blob(repo, state, sha, path):
    validate_commit_file(state, sha, path)
    listed = run(repo, "git", "--literal-pathspecs", "ls-tree", "-z", "--full-tree", sha, "--", path)
    if not listed:
        return {"content": None, "binary": False, "deleted": True}
    meta, _, found = listed.split("\0", 1)[0].partition("\t")
    _, obj_type, oid = meta.split(" ", 2)
    if found != path or obj_type == "tree":
        return {"content": None, "binary": False, "deleted": True}
    if obj_type != "blob":
        return {"content": None, "binary": False, "deleted": False}
    raw = run_bytes(repo, "git", "cat-file", "blob", oid)
    if b"\x00" in raw:
        return {"content": None, "binary": True, "deleted": False}
    try:
        return {"content": raw.decode("utf-8"), "binary": False, "deleted": False}
    except UnicodeDecodeError:
        return {"content": None, "binary": True, "deleted": False}


def source_range(patch, data):
    patch = patch.replace("\r\n", "\n")
    quote = data.get("quote", "").replace("\r\n", "\n").removesuffix("\r")
    if "line" not in data:
        if quote not in patch:
            raise ValueError("引用不在指定差异中")
        return {}
    rows = patch.removesuffix("\n").split("\n")
    start = data["line"]
    end = data.get("end_line", start)
    if type(start) is not int or type(end) is not int or not 1 <= start <= end <= len(rows):
        raise ValueError("行号不在文件差异中")
    selected = rows[start - 1 : end]
    if quote not in "\n".join(selected):
        raise ValueError("引用不在指定差异中")
    if not all(row.startswith((" ", "-", "+")) for row in (selected[0], selected[-1])) or any(
        row.startswith("@@") for row in selected
    ):
        raise ValueError("请选择同一个差异块内的源码行")
    for i in range(start - 2, -1, -1):
        header = re.match(r"^@@ -(\d+)(?:,\d+)? \+(\d+)(?:,\d+)? @@", rows[i])
        if header:
            sign = next((row[0] for row in selected if row.startswith(("-", "+"))), "+")
            prefixes = (" ", sign)
            first = int(header[1 if sign == "-" else 2]) + sum(
                row.startswith(prefixes) for row in rows[i + 1 : start - 1]
            )
            last = first + sum(row.startswith(prefixes) for row in selected) - 1
            return {"side": "old" if sign == "-" else "new", "source_line": first, "source_end": last}
    raise ValueError("差异标题不对应源码行")


def add_comment(repo, state, data):
    required = {"item", "commit", "body"}
    optional = {"file", "line", "end_line", "quote", "expected_item_version"}
    if not required <= data.keys() <= required | optional or not text(data["body"]):
        raise ValueError("需要 item、commit 和非空 body")
    sha, key = data["commit"], data["item"]
    if "expected_item_version" in data:
        expected = data.pop("expected_item_version")
        if (
            not text(key)
            or "file" in data
            or not text(expected)
            or state["versions"]["items"].get(key) != expected
        ):
            raise ValueError("说明已变更或关联已失效，请刷新并重新核对最新说明后再保存批注。")
    if not any(c["sha"] == sha for c in state["commits"]):
        raise ValueError("提交不在评审范围内")
    if (
        not isinstance(data.get("quote", ""), str)
        or ("line" in data and "file" not in data)
        or ("end_line" in data and "line" not in data)
    ):
        raise ValueError("引用须为文本，行号须关联文件")
    note = dict(
        data,
        id=state["next_id"],
        resolved=False,
        created=datetime.now(timezone.utc).isoformat(),
        replies=[],
        outdated=False,
    )
    if key != "":
        linked = next((i for i in state["items"] if i["id"] == key), None)
        if not linked or sha not in linked["commits"]:
            raise ValueError("条目未关联此提交")
        if "file" in data and data["file"] not in linked["files"]:
            raise ValueError("条目未关联此文件")
        note.update(item_text=linked["text"], item_version=state["versions"]["items"][key])
    if "file" in data:
        path = data["file"]
        note.update(source_range(file_diff(repo, state, sha, path), data))
        note["outdated"] = state["versions"]["files"][path] != sha
    state["comments"].append(note)
    state["next_id"] += 1
    return note


def edit_comment(state, number, data, author):
    comments = state["comments"]
    note = next((c for c in comments if c["id"] == number), None)
    if note is None:
        raise LookupError("批注不存在")
    if set(data) == {"resolved"} and isinstance(data["resolved"], bool):
        note.update(data)
    elif set(data) == {"reply"} and text(data["reply"]):
        note["replies"].append(
            {"author": author, "body": data["reply"], "created": datetime.now(timezone.utc).isoformat()}
        )
    elif set(data) == {"delete"} and data["delete"] is True:
        if not note["resolved"]:
            raise ValueError("只能删除已解决的批注")
        comments.remove(note)
        return {"deleted": number}
    else:
        raise ValueError("请提供 resolved、非空 reply 或 delete: true")
    return note


def file_params(query):
    params = parse_qs(query, strict_parsing=True, max_num_fields=2)
    if set(params) != {"commit", "file"}:
        raise ValueError("需要 commit 和 file")
    return params["commit"][0], params["file"][0]


def diff(review, query):
    sha, path = file_params(query)
    with review.state() as state:
        return {"diff": file_diff(review.repo, state, sha, path)}


def file_content(review, query):
    sha, path = file_params(query)
    with review.state() as state:
        return file_blob(review.repo, state, sha, path)


ASSETS = Path(__file__).resolve().parents[1] / "assets"
TAILNET = IPv4Network("100.64.0.0/10")


class Handler(BaseHTTPRequestHandler):
    def allowed_host(self, host):
        address, _, port = host.partition(":")
        if port != str(self.server.server_port):
            return False
        local = self.connection.getsockname()[0]
        if self.server.server_address[0] == "127.0.0.1":
            return address == local
        peer = IPv4Address(self.client_address[0])
        if not (peer.is_loopback or peer in TAILNET or str(peer) == local):
            return False
        if address == local or re.fullmatch(r"[a-z0-9-]+(?:\.[a-z0-9-]+)*\.ts\.net", address):
            return True
        try:
            return IPv4Address(address) in TAILNET
        except ValueError:
            return False

    def respond(self, data, code=200, content_type="application/json"):
        body = data if isinstance(data, bytes) else json.dumps(data).encode()
        self.send_response(code)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.send_header("Content-Security-Policy", "frame-ancestors 'none'")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.end_headers()
        self.wfile.write(body)

    def send_error(self, code, message=None, explain=None):
        self.respond({"error": message or self.responses[code][0]}, code)

    def handle_api(self):
        host = self.headers.get("Host", "")
        origin = f"http://{host}"
        if (
            self.headers.get_all("Host") != [host]
            or not self.allowed_host(host)
            or self.headers.get_all("Origin", [origin]) != [origin]
        ):
            return self.send_error(403, "来源不匹配")
        path, _, query = self.path.partition("?")
        review = self.server.review
        try:
            if self.command == "POST":
                return self.post(review, path)
            if path == "/":
                return self.respond(
                    (ASSETS / "index.html").read_bytes(), content_type="text/html; charset=utf-8"
                )
            if path == "/review-tools.js":
                return self.respond(
                    (ASSETS / "review-tools.js").read_bytes(), content_type="text/javascript; charset=utf-8"
                )
            if path == "/api/state":
                refresh = parse_qs(query).get("refresh") == ["1"]
                with self.server.head_lock, review.state(refresh=refresh, include_stats=True) as state:
                    if state["head"] != self.server.last_head:
                        self.server.last_head = state["head"]
                        print("SHOW_ME_CHANGE_HEAD", self.server.last_head, flush=True)
                return self.respond(state)
            if path == "/api/diff":
                return self.respond(diff(review, query))
            if path == "/api/file":
                return self.respond(file_content(review, query))
            self.send_error(404)
        except (ValueError, TypeError, RecursionError) as exc:
            self.send_error(400, str(exc))
        except ERRORS as exc:
            self.send_error(500, str(exc))

    def post(self, review, path):
        if self.headers.get("Sec-Fetch-Site", "same-origin") != "same-origin":
            return self.send_error(403, "禁止跨站写入")
        if self.headers.get_content_type() != "application/json":
            return self.send_error(415, "需要 application/json")
        size = int(self.headers.get("Content-Length", "0"))
        if not 0 < size <= 1048576:
            raise ValueError("请求长度无效")
        data = json.loads(self.rfile.read(size))
        if not isinstance(data, dict):
            return self.send_error(400, "需要 JSON 对象")
        if path == "/api/reviewed":
            with review.state(write=True) as state:
                result = mark_reviewed(state, data)
        elif path == "/api/comments":
            with review.state(write=True) as state:
                result = add_comment(review.repo, state, data)
        else:
            match = re.fullmatch(r"/api/comments/([1-9][0-9]*)", path)
            if not match:
                return self.send_error(404)
            try:
                with review.state(write=True, local=True) as state:
                    result = edit_comment(state, int(match[1]), data, "user")
            except LookupError as exc:
                return self.send_error(404, str(exc))
        self.respond(result)

    do_GET = do_POST = handle_api


def serve(review, host, port):
    if not 0 <= port <= 65535:
        raise ValueError("无效的端口")
    with ThreadingHTTPServer((host, port), Handler) as server:
        server.review = review
        server.head_lock = Lock()
        with review.state() as state:
            server.last_head = state["head"]
        print(f"http://127.0.0.1:{server.server_port}", flush=True)
        server.serve_forever()


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--repo", default=".")
    parser.add_argument("--review", required=True)
    commands = parser.add_subparsers(dest="command", required=True)
    init = commands.add_parser("init")
    init.add_argument("--base")
    init.add_argument("--head")
    init.add_argument("--title")
    init.add_argument("--pr", type=int)
    commands.add_parser("status")
    commands.add_parser("update").add_argument("file", type=Path)
    comments = commands.add_parser("comments")
    comments.add_argument("--open", action="store_true")
    comments.add_argument("--commit")
    comments.add_argument("--outdated", action="store_true")
    for action in ("reply", "resolve", "reopen", "delete"):
        command = commands.add_parser(action)
        command.add_argument("id", type=int)
        if action == "reply":
            command.add_argument("--body", required=True)
    server = commands.add_parser("serve")
    server.add_argument("--port", type=int, default=0)
    server.add_argument(
        "--host",
        choices=("127.0.0.1", "0.0.0.0"),
        default="127.0.0.1",
        help="Listen locally by default. 0.0.0.0 accepts local and Tailscale IPv4 clients.",
    )
    args = parser.parse_args()
    review = Review(args.repo, args.review)
    if args.command == "init":
        if args.pr is None:
            if not all(map(text, (args.base, args.head, args.title))):
                parser.error("请提供 --base、--head 和 --title，或指定 --pr")
        elif args.pr < 1 or args.base or args.head:
            parser.error("--pr 需要正整数，不能与 --base 或 --head 同用")
        source = {
            "repo": review.repo,
            "base": args.base,
            "head": args.head,
            "title": args.title,
            "pr": args.pr,
        }
        with review.state(write=True, source=source, include_stats=True) as state:
            return state
    if args.command == "update":
        payload = json.loads(args.file.read_bytes())
        with review.state(write=True) as state:
            return update(state, payload)
    if args.command == "comments":
        with review.state(local=True) as state:
            return [
                c
                for c in state["comments"]
                if (not args.open or not c["resolved"])
                and (not args.commit or c["commit"] == args.commit)
                and (not args.outdated or c["outdated"])
            ]
    if args.command in {"reply", "resolve", "reopen", "delete"}:
        if args.command == "reply":
            change = {"reply": args.body}
        elif args.command == "delete":
            change = {"delete": True}
        else:
            change = {"resolved": args.command == "resolve"}
        with review.state(write=True, local=True) as state:
            return edit_comment(state, args.id, change, "agent")
    if args.command == "status":
        with review.state(refresh=True, include_stats=True) as state:
            return state
    serve(review, args.host, args.port)


ERRORS = (OSError, TypeError, ValueError, LookupError, RuntimeError, sqlite3.Error, subprocess.TimeoutExpired)

if __name__ == "__main__":
    try:
        print(json.dumps(main(), ensure_ascii=False))
    except ERRORS as exc:
        sys.exit(str(exc))
