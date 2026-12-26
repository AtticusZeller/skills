#!/usr/bin/env python3
import argparse
import hashlib
import json
import os
import socket
import subprocess as sp
import sys
from contextlib import contextmanager
from pathlib import Path
from tempfile import TemporaryDirectory, mkdtemp
from urllib.parse import urlsplit

from playwright.sync_api import expect, sync_playwright

SKILL = Path(__file__).resolve().parents[1]


def write(path, data):
    path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


@contextmanager
def fixture(root):
    env = dict(os.environ, GIT_CONFIG_GLOBAL=os.devnull, GIT_CONFIG_NOSYSTEM="1")

    def run(*args):
        return sp.check_output(args, cwd=root, text=True, env=env).strip()

    def git(*args):
        return run("git", *args)

    git("init", "-q", "-b", "main")
    git("config", "core.autocrlf", "false")
    git("config", "user.name", "Reader")
    git("config", "user.email", "reader@example.invalid")
    git("commit", "--allow-empty", "-qm", "base")
    git("switch", "-qc", "topic")
    path = "docs/使用说明.md"
    (root / "docs").mkdir()
    (root / path).write_text("source_" + "x" * 600 + "\n" + "".join(f"第 {i} 行的说明\n" for i in range(120)))
    git("add", ".")
    git("commit", "-qm", "补充使用说明")
    first = git("rev-parse", "HEAD")
    (root / "example.txt").write_bytes("示例内容\r\n第二行\r\n".encode())
    git("add", ".")
    git("commit", "-qm", "添加示例")
    last = git("rev-parse", "HEAD")
    cli = [sys.executable, SKILL / "scripts/review.py", "--review", "ui"]
    run(*cli, "init", "--base", "main", "--head", "topic", "--title", "审阅使用说明")
    common = {"group": "快速入门", "section": "阅读和使用"}
    items = [
        dict(
            common,
            id="guide",
            text="阅读使用说明和示例。",
            commits=[first, last],
            files=[path, "example.txt"],
        ),
        dict(
            common,
            id="example",
            text="运行示例。",
            commits=[last],
            files=["example.txt"],
        ),
    ]
    write(root / "summary.json", {"head": last, "items": items})
    run(*cli, "update", "summary.json")
    with sp.Popen([*cli, "serve", "--port", "0"], cwd=root, env=env, stdout=sp.PIPE, text=True) as server:
        try:
            url = server.stdout.readline().strip()
            assert urlsplit(url).hostname == "127.0.0.1"
            yield (
                url,
                lambda *args: json.loads(run(*cli, *(args or ("comments",)))),
                first,
                git,
            )
        finally:
            server.terminate()
            server.wait(timeout=10)
    with socket.socket() as sock:
        assert sock.connect_ex(("127.0.0.1", urlsplit(url).port)) != 0


def scoped_progress(page, url, cli, git, root, folder):
    path = "orders.py"
    lines = ["amount = 10", *[""] * 24, "tax = 1"]

    def commit(message):
        (root / path).write_text("\n".join(lines) + "\n")
        git("add", path)
        git("commit", "-qm", message)
        return git("rev-parse", "HEAD")

    base = commit("初始金额")
    git("branch", "-f", "main", base)
    lines[0] = "amount = 20"
    a = commit("A 调整价格")
    git("commit", "--allow-empty", "-qm", "B 无关提交")
    lines[-1] = "tax = 3"
    c = commit("C 调整税费")
    item = {
        "id": "orders",
        "group": "订单金额和税费都增加了。",
        "section": "结算",
        "text": "价格调到 20 元，税费调到 3 元。",
        "commits": [a, c],
        "files": [path],
    }
    write(root / "scoped.json", {"head": c, "items": [item]})
    cli("update", "scoped.json")
    page.goto(url)
    topic = page.locator(".intent").filter(has_text=item["group"])
    mark = topic.locator(".batch")

    def select(sha):
        page.locator("#selection").click()
        page.locator(f'[data-sha="{sha}"]').check()
        page.get_by_role("button", name="完成", exact=True).click()

    def toggle(button):
        with page.expect_response("**/api/reviewed") as response:
            button.click()
        assert response.value.ok
        return response.value.json()

    file_button = page.locator(".tree-reader .file-state")

    def open_file():
        page.get_by_role("link", name="按文件").click()
        page.locator('.tree-node[data-path="orders.py"]').click()
        expect(page.locator(".tree-reader pre")).to_contain_text("tax = 3")

    for first, other in [(c, a), (a, c)]:
        select(first)
        toggle(mark)
        expect(mark).to_have_attribute("aria-pressed", "true")
        page.locator("#reset").click()
        page.locator("#unread").click()
        expect(topic).to_be_visible()
        expect(mark).to_have_attribute("aria-pressed", "mixed")
        page.screenshot(path=folder / f"unread-{first[:7]}.png")
        reviewed = cli("status")["reviewed"]
        assert item["id"] not in reviewed["items"] and path not in reviewed["files"]
        page.locator("#unread").click()
        open_file()
        toggle(file_button)
        toggle(file_button)
        page.reload()
        page.get_by_role("link", name="提交时间线").click()
        expect(page.locator(f"#c{first} [data-read]")).to_be_checked()
        expect(page.locator(f"#c{other} [data-read]")).not_to_be_checked()
        page.get_by_role("link", name="功能清单").click()
        select(other)
        expect(mark).to_have_attribute("aria-pressed", "false")
        assert toggle(mark)["files"][path] == c
        page.locator("#reset").click()
        expect(mark).to_have_attribute("aria-pressed", "true")
        open_file()
        select(c)
        expect(file_button).to_have_count(0)
        expect(page.locator(".patch-tools")).to_contain_text("仅部分提交")
        page.locator("#reset").click()
        toggle(file_button)
        page.get_by_role("link", name="功能清单").click()
        toggle(mark)
        expect(mark).to_have_attribute("aria-pressed", "false")
    git("branch", "-f", "main", a)
    page.reload()
    expect(page.locator("#meta")).to_contain_text(a[:7])
    toggle(mark)
    git("branch", "-f", "main", base)
    page.reload()
    expect(page.locator("#meta")).to_contain_text(base[:7])
    page.locator("#unread").click()
    expect(topic).to_be_visible()
    assert path not in cli("status")["reviewed"]["files"]


def review_by_file(page, url, cli, folder):
    page.goto(url)
    topic = page.locator(".intent .batch")
    expect(topic).to_have_text("0 / 2")
    expect(page.locator("#meta .counts")).to_have_text("+123−0")
    expect(page.get_by_role("checkbox", name="第 1 条已读")).to_have_count(0)
    page.get_by_role("link", name="按文件").click()
    reader = page.get_by_role("region", name="改后全文")
    tree = page.locator(".tree-node")
    example = tree.filter(has_text="example.txt")
    guide = tree.filter(has_text="使用说明.md")
    expect(example.locator(".counts")).to_have_text("+2−0")
    expect(guide.locator(".counts")).to_have_text("+121−0")
    example.click()
    expect(reader).to_contain_text("示例内容")
    expect(reader).not_to_contain_text("diff --git")
    assert not page.locator(".line-no").count()
    reviewed = page.locator(".tree-reader .file-state")

    def mark(expected):
        with page.expect_response("**/api/reviewed") as response:
            reviewed.click()
        assert response.value.ok
        assert set(response.value.json()["items"]) == set(expected)
        expect(page.locator("#ratio")).to_have_text(f"{len(expected)} / 2")

    mark(["example"])
    guide.click()
    expect(reader).to_contain_text("第 119 行")
    reader.evaluate("el=>el.scrollTo(0,440)")
    page.get_by_role("button", name="差异", exact=True).click()
    expect(page.get_by_label("源码差异")).to_contain_text("第 119 行")
    page.get_by_role("button", name="改后全文", exact=True).click()
    expect(reader).to_contain_text("第 119 行")
    assert reader.evaluate("el=>el.scrollTop") == 440
    mark(["guide", "example"])
    page.reload()
    expect(reader).to_contain_text("第 119 行")
    expect(reviewed).to_have_attribute("aria-pressed", "true")
    page.screenshot(path=folder / "full.png")
    mark(["example"])
    page.get_by_role("link", name="功能清单").click()
    expect(topic).to_have_text("1 / 2")
    expect(topic).to_have_attribute("aria-pressed", "mixed")
    page.locator(".intent .fold").click()
    first = page.get_by_role("checkbox", name="第 1 条已读")
    second = page.get_by_role("checkbox", name="第 2 条已读")
    expect(first).not_to_be_checked()
    expect(second).to_be_checked()
    with page.expect_response("**/api/reviewed"):
        topic.click()
    expect(first).to_be_checked()
    expect(second).to_be_checked()
    expect(topic).to_have_attribute("aria-pressed", "true")
    with page.expect_response("**/api/reviewed"):
        first.click()
    expect(topic).to_have_text("1 / 2")
    page.get_by_role("link", name="按文件").click()
    expect(reader).to_contain_text("第 119 行")
    mark(["example"])
    example.click()
    mark(["example"])
    assert not cli("status")["reviewed"]["files"]
    page.get_by_role("link", name="功能清单").click()
    with page.expect_response("**/api/reviewed"):
        second.click()
    expect(topic).to_have_text("0 / 2")
    page.get_by_role("button", name="收起细节").click()


def exercise(page, url, comments, first, folder, mobile, traffic):
    def press(locator):
        if mobile:
            locator.tap()
        else:
            locator.click()

    def button(label):
        return page.get_by_role("button", name=label, exact=True)

    def capture(name):
        page.screenshot(path=folder / f"{name}.png")
        assert page.evaluate("document.documentElement.scrollWidth <= innerWidth")

    def overflow(pre):
        return pre.evaluate("el=>el.scrollWidth-el.clientWidth")

    page.goto(url)
    expect(page.locator(".entry")).to_have_count(0)
    press(button("展开细节"))
    if not mobile:
        first_row = page.locator(".bodyline").first
        page.mouse.move(0, 0)
        expect(button("批注").first).to_have_css("opacity", "0")
        rect = first_row.bounding_box()
        first_row.hover()
        expect(button("批注").first).to_have_css("opacity", "1")
        assert first_row.bounding_box() == rect
        page.mouse.move(0, 0)
        button("源码 · 2").focus()
        page.keyboard.press("Tab")
        expect(button("批注").first).to_be_focused()
    expect(button("批注").first).to_have_css("opacity", "1")
    press(button("源码 · 2"))
    code = page.get_by_label("源码差异")
    expect(code).to_contain_text("第 119 行")
    assert overflow(code) == 0
    capture("wrapped")
    press(button("自动换行"))
    assert overflow(code) > 0
    code.evaluate("el=>el.scrollLeft=240")
    assert code.evaluate("el=>el.scrollLeft===240")
    assert code.locator(".hunk").first.evaluate("el=>el.offsetWidth >= el.parentNode.scrollWidth-1")
    assert abs(code.locator(".line-no").first.bounding_box()["x"] - code.bounding_box()["x"]) < 2
    press(button("自动换行"))
    assert overflow(code) == 0
    code.hover()
    page.mouse.wheel(0, 240)
    page.wait_for_function('document.querySelector("pre").scrollTop>0')
    start = code.evaluate("el=>el.scrollTop")
    reads = page.get_by_role("checkbox", name="第 1 条已读")
    count = len(traffic["diff"])
    with page.expect_response("**/api/reviewed") as update:
        press(reads)
    assert update.value.ok
    expect(reads).to_be_checked()
    if not mobile:
        expect(reads).to_be_focused()
        page.keyboard.press("Space")
        expect(reads).not_to_be_checked()
    expect(code).to_contain_text("第 119 行")
    assert code.evaluate("el=>el.scrollTop") == start
    assert len(traffic["diff"]) == count
    press(button("批注").first)
    expect(page.get_by_label("批注关联的提交")).to_have_value(first)
    press(page.locator("form").get_by_role("button", name="收起", exact=True))
    press(button("收起源码"))
    expect(code).to_have_count(0)
    press(button("批注").first)
    note = page.get_by_role("textbox", name="批注内容")
    note.fill("请补充输入示例。")
    page.get_by_label("批注关联的提交").select_option(value=first)
    page.route(
        "**/api/comments",
        lambda route: route.fulfill(status=503, json={"error": "连接中断"}),
        times=1,
    )
    press(button("保存批注"))
    expect(page.get_by_text("连接中断", exact=False)).to_be_in_viewport()
    capture("failed-save")
    page.keyboard.press("Escape")
    page.locator(".intent .fold").click()
    expect(button("草稿")).to_be_visible()
    page.reload()
    press(button("批注 · 草稿").first)
    expect(note).to_have_value("请补充输入示例。")
    expect(page.get_by_label("批注关联的提交")).to_have_value(first)
    press(button("保存批注"))
    expect(page.get_by_text("请补充输入示例。", exact=True)).to_be_visible()
    assert [(c["item"], c["commit"], c["body"]) for c in comments()] == [("guide", first, "请补充输入示例。")]
    press(button("再写一条批注"))
    note.press("Escape")
    expect(note).not_to_be_visible()
    expect(button("再写一条批注")).to_be_focused()
    press(button("标记解决"))
    expect(button("重新打开")).to_be_visible()
    assert comments()[0]["resolved"]
    press(button("重新打开"))
    expect(button("标记解决")).to_be_visible()
    assert not comments()[0]["resolved"]
    press(page.get_by_role("link", name="提交时间线"))
    press(button("提交批注").first)
    note.fill("请确认这次提交的范围。")
    press(button("保存批注"))
    expect(page.get_by_text("请确认这次提交的范围。", exact=True)).to_be_visible()
    press(page.get_by_role("link", name="功能清单"))
    press(button("有批注"))
    expect(button("提交批注 · 1")).to_be_visible()
    expect(page.get_by_text("请确认这次提交的范围。", exact=True)).to_be_visible()
    capture("comments")
    assert len(comments()) == 2
    return {
        "scroll_top": start,
        "extra_diff_requests": len(traffic["diff"]) - count,
        "comments": len(comments()),
    }


def revisions(browser, phone, url, cli, git, root, folder, traffic):
    phone.goto(url)
    with phone.expect_response("**/api/reviewed") as post:
        phone.locator(".batch").tap()
    assert post.value.ok
    expect(phone.locator("#ratio")).to_have_text("2 / 2")
    if not phone.locator(".entry").count():
        phone.get_by_role("button", name="展开细节").tap()
    phone.get_by_role("button", name="源码 · 2").tap()
    phone.get_by_role("button", name="批注新文件第 2 行", exact=True).tap()
    composer = phone.locator("#compose")
    expect(composer.locator("blockquote")).to_contain_text("第 0 行")
    composer.get_by_role("textbox").fill("这里从零开始吗？")
    phone.screenshot(path=folder / "line.png")
    composer.get_by_role("button", name="保存批注").tap()
    expect(composer).not_to_be_visible()
    thread = cli()[-1]
    first = thread["commit"]
    assert thread["file"] == "docs/使用说明.md" and thread["quote"].endswith("第 0 行的说明")
    assert not thread["outdated"]
    cli("reply", str(thread["id"]), "--body", "是的，从零开始。")
    desktop = browser.new_page(viewport={"width": 1280, "height": 844})
    desktop.set_default_timeout(5000)
    record(desktop, traffic)
    desktop.goto(url)
    expect(desktop.locator("#ratio")).to_have_text("2 / 2")
    desktop.locator("#inbox").click()
    discussion = desktop.locator(".discussion").filter(has_text="这里从零开始吗？")
    expect(discussion).to_contain_text("是的，从零开始。")
    discussion.get_by_role("button", name="回复", exact=True).click()
    desktop.locator("#compose").get_by_role("textbox").fill("请更新说明。")
    desktop.keyboard.press("Control+Enter")
    expect(discussion).to_contain_text("请更新说明。")
    assert [r["author"] for r in cli()[-1]["replies"]] == ["agent", "user"]
    file = root / thread["file"]
    file.write_text(file.read_text().replace("第 0 行的说明", "第 100 行的说明"))
    git("commit", "-qam", "修订说明")
    desktop.get_by_role("button", name="刷新", exact=True).click()
    expect(discussion).to_contain_text("已过期")
    assert [c["id"] for c in cli("comments", "--outdated")] == [1, thread["id"]]
    desktop.screenshot(path=folder / "outdated.png")
    discussion.locator(".jump").click()
    expect(desktop.locator(".current-line")).to_contain_text("第 0 行")
    expect(desktop.get_by_role("link", name="按文件")).to_have_class("active")
    expect(desktop.locator(".tree-node")).to_have_count(2)
    desktop.locator(".tree-list summary").first.click()
    expect(desktop.locator(".tree-node").filter(has_text="使用说明.md")).not_to_be_visible()
    desktop.locator(".tree-list summary").first.click()
    desktop.locator(".tree-node").filter(has_text="example.txt").click()
    expect(desktop.get_by_label("源码差异")).to_contain_text("示例内容")
    desktop.locator("#inbox").click()
    discussion.get_by_role("button", name="标记解决").click()
    expect(discussion).not_to_be_visible()
    desktop.get_by_role("button", name="含已解决").click()
    assert not desktop.locator("dialog").count()
    discussion.get_by_role("button", name="删除").click()
    discussion.get_by_role("button", name="确认删除").click()
    expect(discussion).to_have_count(0)
    assert [c["id"] for c in cli()] == [1, 2]
    desktop.get_by_role("link", name="功能清单").click()
    expect(desktop.locator("#ratio")).to_have_text("1 / 2")
    desktop.get_by_role("button", name="展开细节").click()
    expect(desktop.get_by_role("checkbox", name="第 1 条已读")).not_to_be_checked()
    expect(desktop.get_by_role("checkbox", name="第 2 条已读")).to_be_checked()
    desktop.locator(".group-body").first.wait_for()
    desktop.locator(".group-body").locator("..").locator("summary").click()
    changed = desktop.locator(".file-row").filter(has_text="使用说明.md").last
    expect(changed).to_contain_text("有新改动")
    expect(desktop.locator(".file-row").filter(has_text="example.txt")).to_contain_text("已阅")
    desktop.locator(".commit summary").first.click()
    desktop.locator(".commit button.path").first.click()
    expect(desktop.locator(".patch .del mark")).to_have_text("0")
    expect(desktop.locator(".patch .add mark")).to_have_text("100")
    desktop.screenshot(path=folder / "revised.png")
    desktop.get_by_role("link", name="源码对照").click()
    desktop.get_by_role("searchbox", name="搜索").fill("example.txt")
    expect(desktop.get_by_label("源码差异")).to_contain_text("示例内容")
    desktop.get_by_role("button", name="收起源码").click()
    desktop.get_by_role("button", name="源码 · 2").click()
    expect(desktop.get_by_label("源码差异")).to_contain_text("示例内容")
    desktop.get_by_role("button", name="批注新文件第 2 行", exact=True).click()
    desktop.locator("#compose textarea").fill("核对 Windows 换行。")
    desktop.keyboard.press("Control+Enter")
    expect(desktop.locator("#compose")).to_be_hidden()
    assert cli()[-1]["source_line"] == 2 and cli()[-1]["quote"] == "+第二行"
    desktop.get_by_role("button", name="重置筛选").click()
    desktop.get_by_role("link", name="提交时间线").click()
    text = desktop.locator(f"#c{first} .entry .text").first
    text.scroll_into_view_if_needed()
    box = text.bounding_box()
    desktop.mouse.move(box["x"] + 1, box["y"] + 10)
    desktop.mouse.down()
    desktop.mouse.move(box["x"] + 62, box["y"] + 10, steps=8)
    desktop.mouse.up()
    desktop.get_by_role("button", name="＋ 批注所选文字").click()
    expect(desktop.locator(".bodyline + #compose")).to_be_in_viewport()
    desktop.locator("#compose textarea").fill("这段请补充。")
    desktop.keyboard.press("Control+Enter")
    expect(desktop.locator("#compose")).not_to_be_visible()
    note = cli()[-1]
    assert note["quote"] and note["quote"] in "阅读使用说明和示例。" and note["commit"] == first
    text.scroll_into_view_if_needed()
    box = text.bounding_box()
    desktop.mouse.move(box["x"] + 1, box["y"] + 12)
    desktop.mouse.down()
    desktop.mouse.move(box["x"] + 72, box["y"] + 12, steps=10)
    desktop.mouse.up()
    desktop.locator("#annotate").click()
    desktop.locator("#compose textarea").fill("必须保留的草稿")
    state = cli("status")
    changed = dict(
        state["items"][0],
        text="补充目录入口。",
        commits=[state["head"]],
        files=["docs/使用说明.md"],
    )
    write(root / "edited.json", {"head": state["head"], "items": [changed]})
    cli("update", "edited.json")
    desktop.keyboard.press("Control+Enter")
    expect(desktop.locator("#compose .save-error")).to_contain_text("保存失败")
    desktop.reload()
    card = desktop.locator(".saved-quote")
    expect(card).to_contain_text("必须保留的草稿")
    expect(card.locator("blockquote")).to_contain_text("阅读")
    card.locator("button").click()
    expect(desktop.locator("#recoverCommit")).to_have_value(state["head"])
    desktop.locator("#recoverQuote").click()
    desktop.keyboard.press("Control+Enter")
    expect(desktop.locator("#compose")).to_be_hidden()
    saved = [c for c in cli() if c["body"] == "必须保留的草稿"]
    assert len(saved) == 1 and saved[0]["item_text"] == changed["text"] and not saved[0].get("quote")
    assert saved[0]["commit"] == state["head"]
    text = desktop.locator(".entry .text").filter(has_text="补充目录入口。").first
    text.dblclick(position={"x": 10, "y": 10})
    desktop.locator("#annotate").click()
    draft = desktop.locator("#compose textarea")
    draft.fill("临时意见")
    draft.press("Escape")
    card.locator("button").click()
    draft.press("Control+a")
    draft.press("Backspace")
    draft.press("Escape")
    expect(card).to_have_count(0)
    git("branch", "-f", "main", first)
    desktop.get_by_role("button", name="刷新", exact=True).click()
    expect(desktop.locator("#meta")).to_contain_text(first[:7])
    desktop.close()


def record(page, traffic):
    page.on("pageerror", lambda e: traffic["errors"].append(str(e)))
    page.on("requestfailed", lambda r: traffic["errors"].append([r.url, r.failure]))
    page.on(
        "console",
        lambda m: traffic["errors"].append(m.text) if m.type == "error" else None,
    )
    page.on(
        "request",
        lambda r: traffic["diff"].append(r.url) if "/api/diff?" in r.url else None,
    )
    page.on(
        "response",
        lambda r: traffic["http"].append([r.request.method, r.url, r.status]),
    )


def main():
    parser = argparse.ArgumentParser(
        description="Exercise the installed or checked-out local panel with isolated Chromium sessions."
    )
    parser.add_argument("--doctor", action="store_true")
    args = parser.parse_args()
    out = Path(mkdtemp(prefix="show-me-change-ui-"))
    print(out, flush=True)
    with sync_playwright() as pw:
        browser = pw.chromium.launch()
        try:
            run = {
                "browser": browser.version,
                "python": sys.version,
                "skill": str(SKILL),
                "sha256": {
                    f.name: hashlib.sha256(f.read_bytes()).hexdigest()
                    for f in [SKILL / "assets/index.html", SKILL / "scripts/review.py"]
                },
            }
            write(out / "run.json", run)
            for width in (390, 1366):
                folder = out / str(width)
                folder.mkdir()
                traffic = {"errors": [], "diff": [], "http": []}
                with (
                    TemporaryDirectory() as tmp,
                    fixture(Path(tmp)) as (url, comments, first, git),
                ):
                    page = browser.new_page(
                        viewport={"width": width, "height": 844},
                        is_mobile=width == 390,
                        has_touch=width == 390,
                    )
                    page.set_default_timeout(5000)
                    record(page, traffic)
                    try:
                        if args.doctor:
                            page.goto(url)
                            expect(page.get_by_role("heading", name="审阅使用说明")).to_be_visible()
                            print(run)
                            return
                        review_by_file(page, url, comments, folder)
                        metrics = exercise(page, url, comments, first, folder, width == 390, traffic)
                        if width == 390:
                            revisions(
                                browser,
                                page,
                                url,
                                comments,
                                git,
                                Path(tmp),
                                folder,
                                traffic,
                            )
                        scoped_progress(page, url, comments, git, Path(tmp), folder)
                        write(folder / "metrics.json", metrics)
                        expected = [503, 400] if width == 390 else [503]
                        assert [
                            (method, status) for method, _, status in traffic["http"] if status >= 400
                        ] == [("POST", status) for status in expected]
                        assert all(
                            isinstance(e, str) and any(str(status) in e for status in expected)
                            for e in traffic["errors"]
                        ), traffic["errors"]
                    except Exception:
                        page.screenshot(path=folder / "failure.png")
                        raise
                    finally:
                        page.close()
                        write(folder / "traffic.json", traffic)
                print(width, metrics, "server closed")
        finally:
            browser.close()


if __name__ == "__main__":
    main()
