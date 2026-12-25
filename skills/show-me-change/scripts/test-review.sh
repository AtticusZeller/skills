#!/usr/bin/env bash
set -euo pipefail
python3 - "$(dirname "$0")/review.py" <<'PY'
import json
import os
import select
import shutil
import subprocess as sp
import sys
from concurrent.futures import ThreadPoolExecutor
from http.client import HTTPConnection
from pathlib import Path
from tempfile import TemporaryDirectory
from urllib.parse import urlencode, urlsplit


def run(*args, fail=False):
    result = sp.run(args, cwd=repo, text=True, capture_output=True)
    assert (result.returncode != 0) == fail, (args, result.stderr, result.stdout)
    assert 'SHOW_ME_CHANGE_HEAD ' not in result.stdout
    return (result.stderr if fail else result.stdout).strip()


def git(*args):
    return run('git', *args)


def update(*items, head=None, fail=False):
    path = root / (items[0]['id'] + '.json')
    path.write_text(json.dumps(dict(head=head or first, items=items)))
    run(*cli, 'update', path, fail=fail)


def api(path, data=None, code=200, **headers):
    conn = HTTPConnection(server.hostname, server.port, timeout=10)
    body = None if data is None else json.dumps(data)
    if data is not None:
        headers.setdefault('Content-Type', 'application/json')
        headers.setdefault('Origin', server.geturl())
    conn.request('GET' if data is None else 'POST', path, body, headers)
    response = conn.getresponse()
    raw = response.read()
    conn.close()
    assert response.status == code, (path, response.status, raw)
    if path == '/':
        return raw
    value = json.loads(raw)
    if code >= 400:
        assert value['error']
    return value


with TemporaryDirectory() as tmp:
    root = Path(tmp)
    repo = root / 'repo'
    repo.mkdir()
    os.environ.update(GIT_CONFIG_GLOBAL=os.devnull, GIT_CONFIG_NOSYSTEM='1')
    git('init', '-q', '-b', 'main')
    git('config', 'user.name', 'Test')
    git('config', 'user.email', 'test@example.com')
    git('commit', '--allow-empty', '-qm', 'base')
    base = git('rev-parse', 'HEAD')
    git('switch', '-qc', 'topic')
    file = ':(glob)* 中文.txt'
    (repo / file).write_text('first\n')
    (repo / 'other').write_text('private\n')
    git('add', '.')
    git('commit', '-qm', 'one')
    first = git('rev-parse', 'HEAD')
    sibling = root / 'sibling'
    git('worktree', 'add', '-q', str(sibling), 'main')
    git('-C', str(sibling), 'commit', '--allow-empty', '-qm', 'main moved')
    script = root / 'scripts/review.py'
    script.parent.mkdir()
    shutil.copy(sys.argv[1], script)
    (root / 'assets').mkdir()
    (root / 'assets/index.html').write_bytes(b'<html>fixture</html>')
    cli = [sys.executable, script, '--review', 'test-1']
    missing = run(*cli, 'status', fail=True)
    assert 'init' in missing and 'Traceback' not in missing
    run(*cli, 'init', '--base', 'main', '--head', 'invalid-ref', '--title', 'Example', fail=True)
    assert run(*cli, 'status', fail=True) == missing
    run(*cli, 'init', '--base', 'main', '--head', 'HEAD', '--title', 'Example')
    state = json.loads(run(*cli, '--repo', sibling, 'status'))
    assert (state['review'], state['title'], state['base'], state['head']) == ('test-1', 'Example', base, first)
    assert state['commits'][0]['files'] == [file, 'other']
    item = dict(id='a', group='A', section='B', text='C', commits=[first], files=[file])
    update(item, dict(item, id='bad', files=['not-in-commit']), fail=True)
    update(dict(item, commits=[base]), fail=True)
    update(item, dict(item, text='different'), fail=True)
    assert not json.loads(run(*cli, 'status'))['items']
    update(item)
    gh = root / 'gh'
    gh.write_text('#!/bin/sh\nset -eu\necho "$3" >> ../calls\ncat ../pr.json\n')
    gh.chmod(0o755)
    os.environ['PATH'] = str(root) + os.pathsep + os.environ['PATH']
    with sp.Popen([*cli, 'serve', '--port', '0'], cwd=repo, stdout=sp.PIPE, stderr=sp.DEVNULL, text=True) as process:
        try:
            server = urlsplit(process.stdout.readline().strip())
            assert server.hostname == '127.0.0.1' and server.port
            assert api('/') == b'<html>fixture</html>'
            diff = '/api/diff?'
            patch = api(diff + urlencode(dict(commit=first, file=file)))['diff']
            assert '+first' in patch and 'private' not in patch
            api(diff + urlencode(dict(commit=base, file=file)), code=400)
            api(diff + urlencode(dict(commit=first, file='*')), code=400)
            comments = '/api/comments'
            note = dict(item='a', commit=first, body='检查一下')
            api(comments, note, 403, Host='example.org')
            api(comments, note, 403, Origin='https://example.org')
            api(comments, note, 403, **{'Sec-Fetch-Site': 'cross-site'})
            api(comments, note, 415, **{'Content-Type': 'text/plain'})
            api(comments, dict(note, item='unknown'), 400)
            saved = api(comments, note)
            assert saved['item_text'] == 'C'
            git('commit', '--allow-empty', '-qm', 'two')
            second = git('rev-parse', 'HEAD')
            assert 'item_text' not in api(comments, dict(note, item='', commit=second))
            assert not select.select([process.stdout], [], [], 0)[0]
            state = api('/api/state')
            assert select.select([process.stdout], [], [], 0)[0]
            assert [c['sha'] for c in state['commits']] == [first, second]
            assert state['commits'][-1]['files'] == [] and state['items'] == [item]
            update(item, fail=True)
            api(comments, dict(note, commit=second), 400)
            changed = dict(item, text='revised', commits=[second], files=[])
            with ThreadPoolExecutor(4) as pool:
                writes = [pool.submit(update, dict(changed, id=i), head=second) for i in 'abc']
                resolved = api(f"{comments}/{saved['id']}", {'resolved': True})
                for write in writes:
                    write.result()
            assert resolved == dict(saved, resolved=True)
            assert [c['commit'] for c in json.loads(run(*cli, 'comments', '--open'))] == [second]
            assert {i['id']: i['text'] for i in api('/api/state')['items']} == dict.fromkeys('abc', 'revised')
            git('switch', '-qc', 'new-topic', base)
            git('commit', '--allow-empty', '-qm', 'rewrite')
            rewritten = git('rev-parse', 'HEAD')
            state = api('/api/state')
            assert [c['subject'] for c in state['commits']] == ['rewrite']
            assert state['comments'][0] == resolved
            api(f"{comments}/{saved['id']}", {'resolved': 'false'}, 400)
            assert api(f"{comments}/{saved['id']}", {'resolved': False}) == saved
            pr = root / 'pr.json'
            metadata = dict(baseRefOid=base, headRefOid=first, title='PR')
            pr.write_text(json.dumps(metadata))
            run(*cli, 'init', '--pr', '7')
            with ThreadPoolExecutor(4) as pool:
                assert all(s['head'] == first for s in pool.map(api, ['/api/state'] * 4))
            assert '+first' in api(diff + urlencode(dict(commit=first, file=file)))['diff']
            api(comments, dict(note, item='', body='PR note'))
            assert api('/api/state')['comments'][-1]['body'] == 'PR note'
            assert (root / 'calls').read_text().splitlines() == ['7', '7']
            pr.write_text(json.dumps(dict(metadata, headRefOid=second)))
            assert json.loads(run(*cli, 'status'))['head'] == second
            update(item, fail=True)
            run(*cli, 'init', '--pr', '8')
            assert api('/api/state')['head'] == second
            assert (root / 'calls').read_text().splitlines() == ['7'] * 4 + ['8'] * 2
        finally:
            process.terminate()
        events = process.stdout.read().splitlines()
        assert events == [f'SHOW_ME_CHANGE_HEAD {sha}' for sha in (second, rewritten, first, second)], events
    assert json.loads(run(*cli, 'comments', '--commit', first))[0] == saved
    assert [c['commit'] for c in json.loads(run(*cli, 'comments', '--open'))] == [first, second, first]
    with sp.Popen([*cli, 'serve', '--host', '0.0.0.0'], cwd=repo,
                  stdout=sp.PIPE, stderr=sp.DEVNULL, text=True) as process:
        try:
            server = urlsplit(process.stdout.readline().strip())
            host = f'100.98.76.54:{server.port}'
            assert api('/api/state', Host=host)['head'] == second
            assert api('/', Host=f'desktop.example.ts.net:{server.port}') == b'<html>fixture</html>'
            remote = dict(item='', commit=second, body='手机批注')
            api(comments, remote, 403, Host=host, Origin='https://example.org')
            api('/api/state', code=403, Host=f'example.org:{server.port}')
            saved = api(comments, remote, Host=host, Origin=f'http://{host}')
            assert json.loads(run(*cli, 'comments'))[-1] == saved
            assert api(diff + urlencode(dict(commit=second, file='unknown')), code=400, Host=host)['error']
        finally:
            process.terminate()
    assert not git('status', '--porcelain')
    print('show-me-change: CLI + HTTP OK')
PY
