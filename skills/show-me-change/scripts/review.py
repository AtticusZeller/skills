#!/usr/bin/env python3
import argparse
import json
import re
import sqlite3
import subprocess
import sys
from contextlib import closing, contextmanager
from datetime import datetime, timezone
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from ipaddress import IPv4Address, IPv4Network
from itertools import takewhile
from pathlib import Path
from threading import Lock
from time import monotonic
from urllib.parse import parse_qs


def run(repo, *command):
    result = subprocess.run(command, cwd=repo, check=False, capture_output=True, timeout=60)
    if result.returncode:
        raise RuntimeError(result.stderr.decode(errors="replace").strip() or "命令失败")
    return result.stdout.decode(errors="replace")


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
    "--diff-merges=first-parent",
    "--no-renames",
    "--no-ext-diff",
    "--no-textconv",
    "--no-color",
    "--no-relative",
)


def history(repo, base, head):
    raw = run(
        repo,
        "git",
        "log",
        "--reverse",
        "--topo-order",
        *DIFF_OPTIONS,
        "--no-show-signature",
        "--name-only",
        "-z",
        "--format=%x00%H%x00%an%x00%aI%x00%s",
        f"{base}..{head}",
        "--",
    )
    fields = iter(raw.split("\0"))
    next(fields)
    for sha in fields:
        author, date, subject = next(fields), next(fields), next(fields)
        files = list(takewhile(bool, fields))
        if files:
            files[0] = files[0].removeprefix("\n")
        yield {"sha": sha, "subject": subject, "author": author, "date": date, "files": files}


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
    state["items"] = list((items | pending).values())
    return {"head": state["head"], "updated": len(payload["items"])}


class Review:
    def __init__(self, repo, slug):
        if not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9._-]{0,127}", slug):
            raise ValueError("无效的 review 名称")
        self.slug = slug
        self.pr_lock = Lock()
        self.cached_source = None
        common = run(repo, "git", "rev-parse", "--path-format=absolute", "--git-common-dir").rstrip("\n")
        self.path = Path(common) / "show-me-change" / f"{slug}.sqlite3"
        self.repo = run(repo, "git", "rev-parse", "--show-toplevel").rstrip("\n")

    def current_revisions(self, source):
        if not source["pr"]:
            return revisions(source)
        with self.pr_lock:
            if self.cached_source != source or monotonic() >= self.expires:
                self.cached_revisions = revisions(source)
                self.cached_source = source
                self.expires = monotonic() + 30
            return self.cached_revisions

    @contextmanager
    def state(self, *, write=False, source=None, refresh=True):
        initial = revisions(source) if source else None
        if source:
            self.path.parent.mkdir(mode=0o700, exist_ok=True)
        elif not self.path.is_file() or not self.path.stat().st_size:
            raise ValueError("请先运行 init")
        with closing(sqlite3.connect(self.path, timeout=65)) as db, db:
            if write:
                db.execute("BEGIN IMMEDIATE")
            if source:
                db.execute("CREATE TABLE IF NOT EXISTS review (id INTEGER PRIMARY KEY, data TEXT)")
            row = db.execute("SELECT data FROM review WHERE id=1").fetchone()
            state = json.loads(row[0]) if row else {"items": [], "comments": []}
            source = source or state.get("source")
            state.pop("source", None)
            if refresh:
                base, head, title = initial or self.current_revisions(source)
                commits = list(history(source["repo"], base, head))
                state.update(review=self.slug, title=title, base=base, head=head, commits=commits)
            yield state
            if write:
                data = {"source": source, "items": state["items"], "comments": state["comments"]}
                db.execute("REPLACE INTO review VALUES (1, ?)", (json.dumps(data),))


def add_comment(state, data):
    if set(data) != {"item", "commit", "body"} or not text(data["body"]):
        raise ValueError("需要 item、commit 和非空 body")
    sha, item = data["commit"], data["item"]
    if not any(c["sha"] == sha for c in state["commits"]):
        raise ValueError("提交不在评审范围内")
    comments = state["comments"]
    note = dict(data, id=len(comments) + 1, resolved=False, created=datetime.now(timezone.utc).isoformat())
    if item != "":
        linked = next((i for i in state["items"] if i["id"] == item), None)
        if not linked or sha not in linked["commits"]:
            raise ValueError("条目未关联此提交")
        note["item_text"] = linked["text"]
    comments.append(note)
    return note


def diff(review, query):
    params = parse_qs(query, strict_parsing=True, max_num_fields=2)
    if set(params) != {"commit", "file"}:
        raise ValueError("需要 commit 和 file")
    sha, path = params["commit"][0], params["file"][0]
    with review.state() as state:
        if not any(c["sha"] == sha and path in c["files"] for c in state["commits"]):
            raise ValueError("无效的提交或文件")
    patch = run(
        review.repo, "git", "--literal-pathspecs", "show", "--format=", *DIFF_OPTIONS, sha, "--", path
    )
    return {"diff": patch}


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

    def respond(self, data, code=200):
        html = isinstance(data, bytes)
        body = data if html else json.dumps(data).encode()
        self.send_response(code)
        self.send_header("Content-Type", "text/html; charset=utf-8" if html else "application/json")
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
                return self.respond((Path(__file__).resolve().parents[1] / "assets/index.html").read_bytes())
            if path == "/api/state":
                with self.server.head_lock, review.state() as state:
                    if state["head"] != self.server.last_head:
                        self.server.last_head = state["head"]
                        print("SHOW_ME_CHANGE_HEAD", self.server.last_head, flush=True)
                return self.respond(state)
            if path == "/api/diff":
                return self.respond(diff(review, query))
            self.send_error(404)
        except (ValueError, RecursionError) as exc:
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
        if path == "/api/comments":
            with review.state(write=True) as state:
                note = add_comment(state, data)
        else:
            match = re.fullmatch(r"/api/comments/([1-9][0-9]*)", path)
            if not match:
                return self.send_error(404)
            if set(data) != {"resolved"} or not isinstance(data["resolved"], bool):
                raise ValueError("需要布尔值 resolved")
            with review.state(write=True, refresh=False) as state:
                index = int(match[1]) - 1
                if index >= len(state["comments"]):
                    return self.send_error(404, "评论不存在")
                note = state["comments"][index]
                note.update(data)
        self.respond(note)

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
        with review.state(write=True, source=source) as state:
            return state
    if args.command == "update":
        payload = json.loads(args.file.read_bytes())
        with review.state(write=True) as state:
            return update(state, payload)
    if args.command == "comments":
        with review.state(refresh=False) as state:
            return [
                c
                for c in state["comments"]
                if (not args.open or not c["resolved"]) and (not args.commit or c["commit"] == args.commit)
            ]
    if args.command == "status":
        with review.state() as state:
            return state
    serve(review, args.host, args.port)


ERRORS = (OSError, TypeError, ValueError, RuntimeError, sqlite3.Error, subprocess.TimeoutExpired)

if __name__ == "__main__":
    try:
        print(json.dumps(main(), ensure_ascii=False))
    except ERRORS as exc:
        sys.exit(str(exc))
