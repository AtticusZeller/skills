#!/usr/bin/env bash
set -euo pipefail
python3 - "$(dirname "$0")/review.py" <<'PY'
import json
import os
import select
import shutil
import sqlite3
import subprocess as sp
import sys
from concurrent.futures import ThreadPoolExecutor
from hashlib import sha256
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
    if code == 200 and path in ('/', '/review-tools.js'):
        media = 'text/html' if path == '/' else 'text/javascript'
        assert response.getheader('Content-Type') == media + '; charset=utf-8'
        assert response.getheader('X-Content-Type-Options') == 'nosniff'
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
    git('config', 'core.autocrlf', 'false')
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
    (root / 'assets/review-tools.js').write_bytes(b'const fixture = 1;')
    cli = [sys.executable, script, '--review', 'test-1']
    missing = run(*cli, 'status', fail=True)
    assert 'init' in missing and 'Traceback' not in missing
    run(*cli, 'init', '--base', 'main', '--head', 'invalid-ref', '--title', 'Example', fail=True)
    assert run(*cli, 'status', fail=True) == missing
    inited = json.loads(run(*cli, 'init', '--base', 'main', '--head', 'HEAD', '--title', 'Example'))
    state = json.loads(run(*cli, '--repo', sibling, 'status'))
    assert (state['review'], state['title'], state['base'], state['head']) == ('test-1', 'Example', base, first)
    assert state['commits'][0]['files'] == [file, 'other']
    expected_stats = {
        file: {'additions': 1, 'deletions': 0, 'binary': False},
        'other': {'additions': 1, 'deletions': 0, 'binary': False},
    }
    assert inited['stats'] == state['stats'] == state['commits'][0]['stats'] == expected_stats
    assert 'auto_reviewed' not in inited and 'next_id' not in inited
    item = dict(id='a', group='A', section='B', text='C', commits=[first], files=[file])
    update(item, dict(item, id='bad', files=['not-in-commit']), fail=True)
    update(dict(item, commits=[base]), fail=True)
    update(item, dict(item, text='different'), fail=True)
    assert not json.loads(run(*cli, 'status'))['items']
    update(item)
    gh = root / 'gh'
    gh.write_text("""#!/usr/bin/env python3
import json, subprocess, sys
from pathlib import Path
pr, hook = Path('../pr.json'), Path('../hook.json')
with Path('../calls').open('a') as log:
    print(sys.argv[3], file=log)
result = pr.read_text()
if hook.exists():
    action = json.loads(hook.read_text())
    hook.unlink()
    if 'advance' in action:
        pr.write_text(json.dumps(action['advance']))
    subprocess.run(action['cli'], stdout=subprocess.DEVNULL, check=True, timeout=5)
print(result)
""")
    gh.chmod(0o755)
    os.environ['PATH'] = str(root) + os.pathsep + os.environ['PATH']
    with sp.Popen([*cli, 'serve', '--port', '0'], cwd=repo, stdout=sp.PIPE, stderr=sp.DEVNULL, text=True) as process:
        try:
            server = urlsplit(process.stdout.readline().strip())
            assert server.hostname == '127.0.0.1' and server.port
            assert api('/') == b'<html>fixture</html>'
            assert api('/review-tools.js') == b'const fixture = 1;'
            api('/review-tools.js', code=403, Host='example.org')
            api('/review-tools.js', code=403, Origin='https://example.org')
            api('/assets/review-tools.js', code=404)
            api('/../scripts/review.py', code=404)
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
            assert dict(resolved, outdated=False) == dict(saved, resolved=True)
            assert [c['commit'] for c in json.loads(run(*cli, 'comments', '--open'))] == [second]
            assert {i['id']: i['text'] for i in api('/api/state')['items']} == dict.fromkeys('abc', 'revised')
            git('switch', '-qc', 'new-topic', base)
            git('commit', '--allow-empty', '-qm', 'rewrite')
            rewritten = git('rev-parse', 'HEAD')
            state = api('/api/state')
            assert [c['subject'] for c in state['commits']] == ['rewrite']
            assert state['comments'][0] == dict(resolved, outdated=True)
            api(f"{comments}/{saved['id']}", {'resolved': 'false'}, 400)
            saved = dict(saved, outdated=True)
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
            anchor = dict(remote, commit=first, file=file, line=patch.split('\n').index('+first') + 1, quote='first')
            saved = api(comments, anchor, Host=host, Origin=f'http://{host}')
            git('switch', '-q', '--detach', second)
            (repo / file).write_text('new PR revision\n')
            git('add', '.')
            git('commit', '-qm', 'touch annotated file')
            newest = git('rev-parse', 'HEAD')
            pr.write_text(json.dumps(dict(metadata, headRefOid=newest)))
            assert json.loads(run(*cli, 'status'))['head'] == newest
            expired = json.loads(run(*cli, 'comments', '--outdated'))
            assert saved['id'] in [c['id'] for c in expired]
            with ThreadPoolExecutor(4) as pool:
                desktop = pool.submit(api, '/api/state')
                mobile = pool.submit(api, '/api/state', Host=host)
                patch_read = pool.submit(api, diff + urlencode(dict(commit=first, file=file)))
                marks = pool.submit(api, '/api/reviewed', {'files': {'other': first}})
                assert desktop.result()['head'] == mobile.result()['head'] == newest
                assert '+first' in patch_read.result()['diff'] and marks.result()['files']['other'] == first
            assert json.loads(run(*cli, 'comments', '--outdated')) == expired
            assert (root / 'calls').read_text().splitlines() == ['7'] * 4 + ['8'] * 4
            pr.write_text(json.dumps(dict(metadata, headRefOid=second)))
            assert api('/api/state?refresh=1', Host=host)['head'] == second
            assert (root / 'calls').read_text().splitlines() == ['7'] * 4 + ['8'] * 5
            assert api('/api/state')['head'] == second
            assert saved['id'] not in [c['id'] for c in json.loads(run(*cli, 'comments', '--outdated'))]
            run(*cli, 'init', '--pr', '9')
            pr.write_text(json.dumps(dict(metadata, headRefOid=newest)))
            hook = root / 'hook.json'
            command = [str(arg) for arg in cli]
            hook.write_text(json.dumps({'cli': command + ['reply', str(saved['id']), '--body', '同步期间回复']}))
            polled = api('/api/state')
            assert polled['head'] == newest
            assert polled['comments'][-1]['replies'][-1]['body'] == '同步期间回复'
            assert '+new PR revision' in api(diff + urlencode(dict(commit=newest, file=file)))['diff']
            assert json.loads(run(*cli, 'comments', '--outdated'))[-1] == polled['comments'][-1]
            assert api('/api/state')['head'] == newest
            pr.write_text(json.dumps(metadata))
            run(*cli, 'init', '--pr', '8')
            pr.write_text(json.dumps(dict(metadata, headRefOid=second)))
            hook.write_text(json.dumps({'cli': command + ['status'], 'advance': dict(metadata, headRefOid=newest)}))
            assert api('/api/state')['head'] == newest
            assert not hook.exists()
            assert json.loads(run(*cli, 'comments', '--outdated'))[-1] == polled['comments'][-1]
            pr.write_text(json.dumps(dict(metadata, headRefOid=second)))
        finally:
            process.terminate()
        assert process.stdout.read().splitlines() == [f'SHOW_ME_CHANGE_HEAD {sha}' for sha in (newest, second, newest)]
    update(item, head=second)
    (root / 'pr.json').unlink()
    assert not json.loads(run(*cli, 'comments', '--outdated'))
    offline = json.loads(run(*cli, 'reply', str(saved['id']), '--body', '离线回复'))
    assert offline['replies'][-1]['author'] == 'agent'
    assert json.loads(run(*cli, 'comments'))[-1] == offline
    assert (root / 'calls').read_text().splitlines() == ['7'] * 4 + ['8'] * 5 + ['9'] * 2 + ['8'] * 4

    git('switch', '-q', 'topic')
    cli[-1] = 'legacy'
    old = dict(note, id=9, created='2025-01-01T12:00:00Z', item_text='C', resolved=False)
    legacy_line = dict(old, id=8, file=file, line=patch.split('\n').index('+first') + 1, quote='first')
    source = dict(repo=str(repo), base='main', head='HEAD', title='Legacy', pr=None)
    db = sqlite3.connect(repo / '.git/show-me-change/legacy.sqlite3')
    with db:
        db.execute('CREATE TABLE review (id INTEGER PRIMARY KEY, data TEXT)')
        db.execute('INSERT INTO review VALUES (1, ?)', (json.dumps(dict(source=source, items=[item], comments=[old, legacy_line])),))
    db.close()
    legacy = json.loads(run(*cli, 'status'))
    assert legacy['comments'][0].items() >= dict(old, replies=[], outdated=False).items()
    assert legacy['reviewed'] == {'items': {}, 'files': {}}
    assert legacy['stats'] == expected_stats and legacy['commits'][0]['stats'] == expected_stats
    assert legacy['commits'][1]['files'] == [] and legacy['commits'][1]['stats'] == {}
    assert 'auto_reviewed' not in legacy
    assert legacy['comments'][1].items() >= dict(legacy_line, source_line=1, source_end=1, side='new').items()
    git('switch', '-qc', 'legacy-update')
    (repo / file).write_text('another version\n')
    git('add', '.')
    git('commit', '-qm', 'advance tracked branch')
    assert [c['id'] for c in json.loads(run(*cli, 'comments', '--outdated'))] == [9, 8]
    git('switch', '-q', 'topic')
    assert not json.loads(run(*cli, 'comments', '--outdated'))
    update(item, dict(item, id='b', files=['other']), dict(item, id='both', files=['other', file]),
           head=second)
    with sp.Popen([*cli, 'serve'], cwd=repo, stdout=sp.PIPE, stderr=sp.DEVNULL, text=True) as process:
        try:
            server = urlsplit(process.stdout.readline().strip())
            progress = '/api/reviewed'
            v = api('/api/state')['versions']
            assert v['files'] == {file: first, 'other': first}
            with ThreadPoolExecutor(2) as pool:
                list(pool.map(lambda k: api(progress, {k: v[k]}), ['items', 'files']))
            assert api('/api/state')['reviewed'] == v
            api(progress, {'items': {'a': None}, 'files': {'unknown': None}}, 400)
            api(progress, {'items': {'missing': None}}, 400)
            api(progress, {'files': []}, 400)
            api(progress, {'items': {'a': 'stale'}}, 400)
            assert json.loads(run(*cli, '--repo', sibling, 'status'))['reviewed'] == v
            line = patch.split('\n').index('+first') + 1
            anchor = dict(note, item='', file=file, line=line, quote='first')
            for invalid in [dict(note, line=1), dict(anchor, line=0), dict(anchor, line=True),
                            dict(anchor, line=line+1), dict(anchor, line=1), dict(anchor, file='*'),
                            dict(anchor, commit=second), dict(note, quote=1)]:
                api(comments, invalid, 400)
            code = api(comments, anchor)
            assert code['id'] == 10 and code['line'] == line and not code['outdated']
            commit_note = api(comments, dict(note, item=''))
            checked = dict(note, quote='C', expected_item_version=v['items']['a'])
            for invalid in [dict(checked, item=''), dict(checked, item='missing'), dict(checked, commit=second),
                            dict(checked, expected_item_version=None)]:
                api(comments, invalid, 400)
            summary = api(comments, checked)
            assert summary['item_version'] == v['items']['a'] and 'expected_item_version' not in summary
            git('commit', '--allow-empty', '-qm', 'unrelated')
            assert api('/api/state')['versions'] == v
            (repo / file).write_text('edited\n')
            git('add', '.')
            git('commit', '-qm', 'touch')
            current = git('rev-parse', 'HEAD')
            state = api('/api/state')
            now = state['versions']
            assert now['files'] == {file: current, 'other': first}
            assert now['items']['a'] != v['items']['a'] and now['items']['b'] == v['items']['b']
            assert now['items']['both'] != v['items']['both']
            api(progress, {'files': {'other': None, file: first}}, 400)
            assert api('/api/state')['reviewed'] == v
            assert api(progress, {'items': {'a': None}, 'files': {file: None},
                      'expected': {'items': {'a': now['items']['a']}, 'files': {file: now['files'][file]}}}) == {
                'items': {key: v['items'][key] for key in ('b', 'both')}, 'files': {'other': first}}
            assert api(progress, now) == now
            outdated = json.loads(run(*cli, 'comments', '--outdated', '--open', '--commit', first))
            assert [c['id'] for c in outdated] == [9, 8, code['id'], summary['id']]
            assert outdated[2]['quote'] == 'first' and outdated[2]['line'] == line
            assert commit_note in state['comments']
            update(dict(item, id='both', files=['other']), head=current)
            assert api('/api/state')['versions']['items']['both'] != now['items']['both']
            changed_b = dict(item, id='b', files=['other'], text='改写')
            update(changed_b, head=current)
            revised = api('/api/state')['versions']
            assert revised['items']['b'] != now['items']['b']
            stale = dict(note, item='b', quote='C', expected_item_version=now['items']['b'])
            prior = json.loads(run(*cli, 'comments'))
            assert '重新核对' in api(comments, stale, 400)['error']
            assert json.loads(run(*cli, 'comments')) == prior
            update(dict(changed_b, commits=[first, second]), head=current)
            assert api('/api/state')['versions']['items']['b'] != revised['items']['b']
            thread = f"{comments}/{code['id']}"
            api(thread, {'delete': True}, 400)
            api(thread, {'reply': ' '}, 400)
            api(thread, {'reply': '用户补充', 'author': 'agent'}, 400)
            assert api(thread, {'reply': '用户补充'})['replies'][0]['author'] == 'user'
            replied = json.loads(run(*cli, 'reply', str(code['id']), '--body', 'Agent 答复'))
            assert [(r['author'], r['body']) for r in replied['replies']] == [
                ('user', '用户补充'), ('agent', 'Agent 答复')]
            assert all(r['created'] for r in replied['replies'])
            assert replied['outdated'] and not replied['resolved']
            assert json.loads(run(*cli, 'resolve', '10'))['resolved']
            assert not json.loads(run(*cli, 'reopen', '10'))['resolved']
            run(*cli, 'delete', '10', fail=True)
            api(thread, {'resolved': True})
            assert api(thread, {'delete': True}) == {'deleted': 10}
            api(thread, {'reply': 'removed'}, 404)
            run(*cli, 'resolve', str(summary['id']))
            assert json.loads(run(*cli, 'delete', str(summary['id']))) == {'deleted': summary['id']}
            newer = api(comments, note)
            assert newer['id'] > summary['id'] and not newer['outdated']
            assert [c['id'] for c in json.loads(run(*cli, 'comments'))] == [9, 8, commit_note['id'], newer['id']]
            api(comments, dict(note, file='other', quote='private'), 400)

            middle = ''.join(f'row {i}\r\n' for i in range(10))
            for top, tail in [('old\r\nold two', 'old tail'), ('new\r\n\r\nnew three', 'new tail')]:
                (repo / 'rows').write_bytes(('intro\r\n' + top + '\r\n' + middle + tail).encode())
                (repo / 'sibling').write_text(tail)
                git('add', '.')
                git('commit', '-qm', tail)
            head = git('rev-parse', 'HEAD')
            multi = dict(item, id='range', commits=[head], files=['rows', 'sibling'])
            update(multi, head=head)
            rows = api(diff + urlencode(dict(commit=head, file='rows')))['diff'].split('\n')
            assert rows[8:11] == ['+new\r', '+\r', '+new three\r']
            line_note = dict(note, item='range', commit=head, file='rows')
            for bad in [dict(end_line=9), dict(line=8, end_line=7), dict(line=9, end_line=True),
                        dict(line=9, end_line=23), dict(line=5), dict(line=20), dict(line=14, end_line=16),
                        dict(line=9, end_line=11, quote='+new\n+new three')]:
                api(comments, dict(line_note, **bad), 400)
            for start, end, quote, side, a, b in [
                (7, 8, '-old\n-old two', 'old', 2, 3),
                (6, 8, 'intro\n-old\n-old two', 'old', 1, 3),
                (7, 11, '\n'.join(rows[6:11]), 'old', 2, 3),
                (19, 21, '\n'.join(rows[18:21]), 'old', 14, 14),
                (10, 10, '+', 'new', 3, 3),
                (12, 12, 'row 0', 'new', 5, 5),
                (19, 19, 'old tail', 'old', 14, 14),
                (21, 21, 'new tail', 'new', 15, 15),
                (9, 11, 'new\r\n+\r\n+new', 'new', 2, 4),
            ]:
                data = dict(line_note, line=start, end_line=end, quote=quote)
                anchored = api(comments, data)
                assert anchored.items() >= dict(data, side=side, source_line=a, source_end=b).items()
            text_only = api(comments, dict(note, item='range', commit=head))
            for path in ['sibling', 'rows']:
                (repo / path).write_text('another change\n')
                git('add', '.')
                git('commit', '-qm', path)
                notes = json.loads(run(*cli, 'comments', '--commit', head))
                assert notes[-1] == dict(text_only, outdated=True)
                assert notes[-2] == dict(anchored, outdated=path == 'rows')
            git('switch', '-q', '--detach', head)
            assert json.loads(run(*cli, 'comments', '--commit', head))[-2] == anchored
            git('switch', '-q', '--detach', second)
            assert json.loads(run(*cli, 'comments', '--commit', head))[-2] == dict(anchored, outdated=True)
            assert json.loads(run(*cli, 'status'))['reviewed'] == now

            (repo / file).write_text('third\n')
            git('add', '.')
            git('commit', '-qm', 'third')
            third = git('rev-parse', 'HEAD')
            update(dict(item, id='mixed', commits=[first, second]),
                   dict(item, id='current', commits=[third]), head=third)
            run(*cli, 'init', '--base', first, '--head', 'HEAD', '--title', 'advanced base')
            narrowed = api('/api/state')
            tokens = narrowed['versions']['items']
            assert [c['sha'] for c in narrowed['commits']] == [second, third]
            assert item in narrowed['items'] and narrowed['comments'][0]['id'] == 9
            assert narrowed['comments'][0]['outdated']
            action = {'items': {'current': tokens['current']}, 'coverage': {file: third}}
            assert api(progress, action)['files'].get(file) != third
            api(progress, {'items': {'mixed': tokens['mixed']}})
            assert api(progress, action)['files'][file] == third
            assert api('/api/state')['comments'] == narrowed['comments']
        finally:
            process.terminate()
    git('switch', '-qc', 'stats-base', base)
    (repo / 'keep.txt').write_text('k1\nk2\n')
    (repo / 'orig.txt').write_text('o1\no2\no3\n')
    (repo / 'mode.sh').write_text('echo hi\n')
    (repo / 'to_dir').write_text('was file\n')
    (repo / 'unchanged.txt').write_text('static\n')
    git('add', '.')
    git('commit', '-qm', 'stats base')
    sbase = git('rev-parse', 'HEAD')

    subrepo = root / 'subrepo'
    subrepo.mkdir()
    run('git', '-C', str(subrepo), 'init', '-q', '-b', 'main')
    run('git', '-C', str(subrepo), 'config', 'user.name', 'Test')
    run('git', '-C', str(subrepo), 'config', 'user.email', 'test@example.com')
    (subrepo / 'x.txt').write_text('sub\n')
    run('git', '-C', str(subrepo), 'add', '.')
    run('git', '-C', str(subrepo), 'commit', '-qm', 'sub')
    sub_sha = run('git', '-C', str(subrepo), 'rev-parse', 'HEAD')

    secret_file = root / 'outside-secret.txt'
    secret_file.write_text('TOP_SECRET_DATA\n')

    git('switch', '-qc', 'stats-side', sbase)
    (repo / 'side.txt').write_text('s1\ns2\n')
    git('add', '.')
    git('commit', '-qm', 'side branch')
    side_sha = git('rev-parse', 'HEAD')

    git('switch', '-qc', 'stats-topic', sbase)
    git('commit', '--allow-empty', '-qm', 'empty commit')
    sc_empty = git('rev-parse', 'HEAD')

    tab_path = 'dir/a\tb 中文.txt'
    (repo / 'dir').mkdir()
    (repo / tab_path).write_text('t1\nt2\n')
    (repo / 'bin.dat').write_bytes(b'\x00\x01\x02\xff')
    (repo / 'nonutf8.dat').write_bytes(b'\xff\xfe\x80\x81')
    (repo / 'empty.txt').write_bytes(b'')
    (repo / 'mode.sh').chmod(0o755)
    (repo / 'orig.txt').rename(repo / 'moved.txt')
    (repo / 'ephemeral.txt').write_text('e1\ne2\ne3\n')
    (repo / 'net.txt').write_text('n1\nn2\n')
    (repo / 'link_secret').symlink_to(str(secret_file))
    (repo / 'link_dangling').symlink_to('missing/target')
    git('add', '-A')
    git('update-index', '--add', '--cacheinfo', f'160000,{sub_sha},submod')
    git('commit', '-qm', 'c1 rich')
    sc1 = git('rev-parse', 'HEAD')

    (repo / 'ephemeral.txt').write_text('e1\ne2-mod\ne3\ne4\n')
    (repo / 'net.txt').write_text('n1\nn2-mod\nn3\n')
    (repo / 'to_dir').unlink()
    (repo / 'to_dir').mkdir()
    (repo / 'to_dir/child.txt').write_text('child\n')
    git('add', '-A')
    git('commit', '-qm', 'c2 modify')
    sc2 = git('rev-parse', 'HEAD')

    (repo / 'ephemeral.txt').unlink()
    git('add', '-A')
    git('commit', '-qm', 'c3 revert ephemeral')
    sc3 = git('rev-parse', 'HEAD')

    git('merge', '--no-ff', '-qm', 'c4 merge side', 'stats-side')
    sc4 = git('rev-parse', 'HEAD')

    cli[-1] = 'stats-test'
    init_stats = json.loads(run(*cli, 'init', '--base', sbase, '--head', 'HEAD', '--title', 'Stats'))
    commits_by_sha = {c['sha']: c for c in init_stats['commits']}
    assert commits_by_sha[sc_empty]['files'] == [] and commits_by_sha[sc_empty]['stats'] == {}
    assert commits_by_sha[sc1]['stats'][tab_path] == {'additions': 2, 'deletions': 0, 'binary': False}
    assert commits_by_sha[sc1]['stats']['bin.dat'] == {'additions': 0, 'deletions': 0, 'binary': True}
    assert commits_by_sha[sc1]['stats']['mode.sh'] == {'additions': 0, 'deletions': 0, 'binary': False}
    assert commits_by_sha[sc1]['stats']['orig.txt'] == {'additions': 0, 'deletions': 3, 'binary': False}
    assert commits_by_sha[sc1]['stats']['moved.txt'] == {'additions': 3, 'deletions': 0, 'binary': False}
    assert commits_by_sha[sc1]['stats']['ephemeral.txt'] == {'additions': 3, 'deletions': 0, 'binary': False}
    assert commits_by_sha[sc1]['stats']['net.txt'] == {'additions': 2, 'deletions': 0, 'binary': False}
    assert commits_by_sha[sc2]['stats']['ephemeral.txt'] == {'additions': 2, 'deletions': 1, 'binary': False}
    assert commits_by_sha[sc2]['stats']['net.txt'] == {'additions': 2, 'deletions': 1, 'binary': False}
    assert commits_by_sha[sc3]['stats']['ephemeral.txt'] == {'additions': 0, 'deletions': 4, 'binary': False}
    assert commits_by_sha[side_sha]['stats']['side.txt'] == {'additions': 2, 'deletions': 0, 'binary': False}
    assert commits_by_sha[sc4]['stats'] == {'side.txt': {'additions': 2, 'deletions': 0, 'binary': False}}
    assert 'ephemeral.txt' not in init_stats['stats']
    assert init_stats['stats']['net.txt'] == {'additions': 3, 'deletions': 0, 'binary': False}
    assert init_stats['stats'][tab_path] == {'additions': 2, 'deletions': 0, 'binary': False}
    assert init_stats['stats']['bin.dat'] == {'additions': 0, 'deletions': 0, 'binary': True}
    assert init_stats['stats']['mode.sh'] == {'additions': 0, 'deletions': 0, 'binary': False}
    assert init_stats['stats']['orig.txt'] == {'additions': 0, 'deletions': 3, 'binary': False}
    assert init_stats['stats']['moved.txt'] == {'additions': 3, 'deletions': 0, 'binary': False}
    assert init_stats['stats']['side.txt'] == {'additions': 2, 'deletions': 0, 'binary': False}
    assert tab_path in commits_by_sha[sc1]['files']

    update(
        dict(id='i_one', group='G', section='S', text='one', commits=[sc1], files=[tab_path]),
        dict(id='i_two', group='G', section='S', text='two', commits=[sc1, sc2], files=[tab_path, 'net.txt']),
        dict(id='i_exp', group='G', section='S', text='exp', commits=[sc1, sc2], files=[tab_path, 'net.txt']),
        dict(id='i_empty', group='G', section='S', text='empty', commits=[sc_empty], files=[]),
        dict(id='i_side', group='G', section='S', text='side', commits=[sc4], files=['side.txt']),
        head=sc4,
    )
    db_path = repo / '.git/show-me-change/stats-test.sqlite3'
    db = sqlite3.connect(db_path)
    with db:
        rec = json.loads(db.execute('SELECT data FROM review WHERE id=1').fetchone()[0])
        rec.pop('auto_reviewed', None)
        rec['items'].append(
            dict(id='i_unknown', group='G', section='S', text='ghost', commits=[sc1], files=[tab_path, 'ghost.txt'])
        )
        db.execute('UPDATE review SET data=? WHERE id=1', (json.dumps(rec),))
    db.close()

    real_git = shutil.which('git')
    git_log_file = root / 'git-calls.log'
    git_wrap_dir = root / 'git-bin'
    git_wrap_dir.mkdir()
    git_wrap = git_wrap_dir / 'git'
    git_wrap.write_text(
        f"#!/usr/bin/env python3\n"
        f"import os, sys\n"
        f"with open({str(git_log_file)!r}, 'a') as f:\n"
        f"    f.write(' '.join(sys.argv[1:]) + '\\n')\n"
        f"os.execv({real_git!r}, [{real_git!r}, *sys.argv[1:]])\n"
    )
    git_wrap.chmod(0o755)
    serve_env = dict(os.environ, PATH=str(git_wrap_dir) + os.pathsep + os.environ['PATH'])

    def take_git_calls():
        if not git_log_file.exists():
            return []
        lines = git_log_file.read_text().splitlines()
        git_log_file.write_text('')
        return lines

    with sp.Popen([*cli, 'serve', '--port', '0'], cwd=repo, stdout=sp.PIPE, stderr=sp.DEVNULL,
                  text=True, env=serve_env) as process:
        try:
            server = urlsplit(process.stdout.readline().strip())
            take_git_calls()

            st = api('/api/state')
            calls = take_git_calls()
            assert sum(c.startswith('log ') and '--numstat' in c for c in calls) == 1, calls
            assert sum(c.startswith('diff ') and '--numstat' in c for c in calls) == 1, calls
            assert st['stats'] == init_stats['stats']

            assert api('/api/state')['stats'] == init_stats['stats']
            calls = take_git_calls()
            assert not any(c.startswith(('log ', 'diff ')) for c in calls), calls

            file_ep = '/api/file?'
            assert api(file_ep + urlencode(dict(commit=sc1, file=tab_path))) == {
                'content': 't1\nt2\n', 'binary': False, 'deleted': False
            }
            assert api(file_ep + urlencode(dict(commit=sc1, file='net.txt'))) == {
                'content': 'n1\nn2\n', 'binary': False, 'deleted': False
            }
            assert api(file_ep + urlencode(dict(commit=sc2, file='net.txt'))) == {
                'content': 'n1\nn2-mod\nn3\n', 'binary': False, 'deleted': False
            }
            assert api(file_ep + urlencode(dict(commit=sc1, file='empty.txt'))) == {
                'content': '', 'binary': False, 'deleted': False
            }
            assert api(file_ep + urlencode(dict(commit=sc3, file='ephemeral.txt'))) == {
                'content': None, 'binary': False, 'deleted': True
            }
            assert api(file_ep + urlencode(dict(commit=sc2, file='to_dir'))) == {
                'content': None, 'binary': False, 'deleted': True
            }
            assert api(file_ep + urlencode(dict(commit=sc1, file='bin.dat'))) == {
                'content': None, 'binary': True, 'deleted': False
            }
            assert api(file_ep + urlencode(dict(commit=sc1, file='nonutf8.dat'))) == {
                'content': None, 'binary': True, 'deleted': False
            }
            sym = api(file_ep + urlencode(dict(commit=sc1, file='link_secret')))
            assert sym == {'content': str(secret_file), 'binary': False, 'deleted': False}
            assert 'TOP_SECRET_DATA' not in (sym['content'] or '')
            assert api(file_ep + urlencode(dict(commit=sc1, file='link_dangling'))) == {
                'content': 'missing/target', 'binary': False, 'deleted': False
            }
            assert api(file_ep + urlencode(dict(commit=sc1, file='submod'))) == {
                'content': None, 'binary': False, 'deleted': False
            }
            api(file_ep + urlencode(dict(commit=sbase, file='keep.txt')), code=400)
            api(file_ep + urlencode(dict(commit=sc1, file='unchanged.txt')), code=400)
            api(file_ep + urlencode(dict(commit=sc1, file='../outside-secret.txt')), code=400)
            api(file_ep + urlencode(dict(commit=sc1, file='*')), code=400)
            api(file_ep + urlencode(dict(commit=sc1)), code=400)
            api(file_ep + urlencode(dict(commit=sc1, file=tab_path)), code=403, Host='example.org')
            api(file_ep + urlencode(dict(commit=sc1, file=tab_path)), code=403, Origin='https://example.org')

            api(diff + urlencode(dict(commit=sc1, file=tab_path)))
            api(comments, dict(item='', commit=sc1, body='cache check'))
            calls = take_git_calls()
            assert not any('--numstat' in c or c.startswith(('log ', 'diff ')) for c in calls), calls

            v = st['versions']
            r = api('/api/reviewed', {'items': {'i_exp': v['items']['i_exp']}})
            assert set(r) == {'items', 'files'} and r['items'] == {'i_exp': v['items']['i_exp']}

            r = api('/api/reviewed', {'files': {tab_path: v['files'][tab_path]}})
            assert r['items'] == {'i_exp': v['items']['i_exp'], 'i_one': v['items']['i_one']}
            assert 'i_two' not in r['items'] and 'i_empty' not in r['items'] and 'i_unknown' not in r['items']

            r = api('/api/reviewed', {'files': {'net.txt': v['files']['net.txt']}})
            assert r['items'] == {
                'i_exp': v['items']['i_exp'],
                'i_one': v['items']['i_one'],
                'i_two': v['items']['i_two'],
            }

            r = api('/api/reviewed', {'files': {'net.txt': None}, 'expected': {'files': {'net.txt': v['files']['net.txt']}}})
            assert r['items'] == {'i_exp': v['items']['i_exp'], 'i_one': v['items']['i_one']}

            api('/api/reviewed', {'items': {'i_one': v['items']['i_one']}})
            r = api('/api/reviewed', {'files': {tab_path: None}, 'expected': {'files': {tab_path: v['files'][tab_path]}}})
            assert r['items'] == {'i_exp': v['items']['i_exp'], 'i_one': v['items']['i_one']}

            with ThreadPoolExecutor(2) as pool:
                f_a = pool.submit(api, '/api/reviewed', {'files': {tab_path: v['files'][tab_path]}})
                f_b = pool.submit(api, '/api/reviewed', {'files': {'net.txt': v['files']['net.txt']}})
                f_a.result()
                f_b.result()
            cur_rev = api('/api/state')['reviewed']
            assert cur_rev['files'][tab_path] == v['files'][tab_path]
            assert cur_rev['files']['net.txt'] == v['files']['net.txt']
            assert cur_rev['items']['i_two'] == v['items']['i_two']

            r = api('/api/reviewed', {'items': {'i_two': None}, 'expected': {'items': {'i_two': v['items']['i_two']}}})
            assert 'i_two' not in r['items']
            assert 'i_two' not in api('/api/state')['reviewed']['items']
            r = api('/api/reviewed', {'files': {'side.txt': v['files']['side.txt']}})
            assert r['items']['i_side'] == v['items']['i_side'] and 'i_two' not in r['items']
            late = dict(id='late', group='G', section='S', text='late', commits=[sc4], files=['side.txt'])
            update(late, head=sc4)
            live = api('/api/state')
            assert live['reviewed']['items']['late'] == live['versions']['items']['late']
            update(dict(late, text='revised'), head=sc4)
            live = api('/api/state')
            assert live['reviewed']['items']['late'] != live['versions']['items']['late']
            assert 'i_two' not in live['reviewed']['items']
            api('/api/reviewed', {'files': {'side.txt': None}, 'expected': {'files': {'side.txt': v['files']['side.txt']}}})
            assert 'late' not in api('/api/state')['reviewed']['items']
            r = api('/api/reviewed', {'files': {'net.txt': v['files']['net.txt']}})
            assert 'i_two' not in r['items']
            api('/api/reviewed', {'files': {'net.txt': None}, 'expected': {'files': {'net.txt': v['files']['net.txt']}}})
            r = api('/api/reviewed', {'files': {'net.txt': v['files']['net.txt']}})
            assert r['items']['i_two'] == v['items']['i_two']

            (repo / 'net.txt').write_text('n1\nn2-mod\nn3\nn4\n')
            git('add', '.')
            git('commit', '-qm', 'c5 touch net')
            sc5 = git('rev-parse', 'HEAD')
            take_git_calls()
            assert api(file_ep + urlencode(dict(commit=sc5, file='net.txt'))) == {
                'content': 'n1\nn2-mod\nn3\nn4\n', 'binary': False, 'deleted': False
            }
            assert '+n4' in api(diff + urlencode(dict(commit=sc5, file='net.txt')))['diff']
            calls = take_git_calls()
            assert not any('--numstat' in c or c.startswith('diff ') for c in calls), calls

            st5 = api('/api/state')
            calls = take_git_calls()
            assert sum(c.startswith('log ') and '--numstat' in c for c in calls) == 1, calls
            assert sum(c.startswith('diff ') and '--numstat' in c for c in calls) == 1, calls
            assert st5['stats']['net.txt'] == {'additions': 4, 'deletions': 0, 'binary': False}
            v5 = st5['versions']
            assert st5['reviewed']['items']['i_two'] != v5['items']['i_two']
            r = api('/api/reviewed', {'files': {tab_path: None}, 'expected': {'files': {tab_path: v5['files'][tab_path]}}})
            assert 'i_two' not in r['items'] and 'i_exp' in r['items']
            r = api('/api/reviewed', {'files': {tab_path: v5['files'][tab_path]}})
            assert 'i_two' not in r['items']
            r = api('/api/reviewed', {'files': {'net.txt': v5['files']['net.txt']}})
            assert r['items']['i_two'] == v5['items']['i_two']

            run(*cli, 'init', '--base', sc4, '--head', 'HEAD', '--title', 'Stats narrowed')
            st_nar = api('/api/state')
            assert [c['sha'] for c in st_nar['commits']] == [sc5]
            assert st_nar['stats'] == {'net.txt': {'additions': 1, 'deletions': 0, 'binary': False}}
            api('/api/reviewed', {'items': {'i_two': None}, 'files': {'net.txt': None},
                      'expected': {'items': {'i_two': st_nar['versions']['items']['i_two']}, 'files': {'net.txt': sc5}}})
            r = api('/api/reviewed', {'files': {'net.txt': sc5}})
            assert 'i_two' not in r['items']
        finally:
            process.terminate()

    git('switch', '-qc', 'fixes-base', base)
    (repo / 'orders.py').write_text('order = 0\n')
    (repo / 'tax.py').write_text('tax = 0\n')
    (repo / 'price.py').write_text('discount = 0\n')
    (repo / 'doc.md').write_text('doc0\n')
    (repo / 'rules').write_text('flat rate\n')
    (repo / 'multi.py').write_text('m0\n')
    git('add', '.')
    git('commit', '-qm', 'fixes base')
    fbase = git('rev-parse', 'HEAD')

    git('switch', '-qc', 'fixes-topic', fbase)
    (repo / 'orders.py').write_text('order = 1\n')
    (repo / 'tax.py').write_text('tax = 1\n')
    (repo / 'price.py').write_text('discount = 1\n')
    (repo / 'doc.md').write_text('doc1\n')
    (repo / 'multi.py').write_text('m1\n')
    (repo / 'rules').unlink()
    (repo / 'rules').mkdir()
    (repo / 'rules/default.py').write_text('RATE = 3\n')
    git('add', '-A')
    git('commit', '-qm', 'commit A')
    ca = git('rev-parse', 'HEAD')

    (repo / 'doc.md').write_text('doc2\n')
    (repo / 'tax.py').write_text('tax = 2\n')
    (repo / 'multi.py').write_text('m2\n')
    (repo / 'rules/default.py').unlink()
    (repo / 'rules').rmdir()
    (repo / 'rules').write_text('restored\n')
    git('add', '-A')
    git('commit', '-qm', 'commit B')
    cb = git('rev-parse', 'HEAD')

    (repo / 'orders.py').write_text('order = 3\n')
    (repo / 'only_c.py').write_text('c_only\n')
    (repo / 'multi.py').write_text('m3\n')
    git('add', '.')
    git('commit', '-qm', 'commit C')
    cc = git('rev-parse', 'HEAD')

    cli[-1] = 'fixes-test'
    run(*cli, 'init', '--base', fbase, '--head', 'HEAD', '--title', 'Fixes')
    item_ac = dict(id='ac', group='订单逻辑', section='主流程', text='合并两次订单修改', commits=[ca, cc], files=['orders.py'])
    item_abc = dict(id='abc', group='订单逻辑', section='主流程', text='跨三提交修改', commits=[ca, cb, cc], files=['orders.py'])
    item_b = dict(id='b_only', group='辅助文档', section='说明', text='辅助文档单独更新', commits=[cb], files=['doc.md'])
    item_a = dict(id='a_only', group='仅A', section='旧提交', text='仅A变更', commits=[ca], files=['price.py'])
    item_terms = dict(id='terms', group='每笔订单结算时减一元。', section='优惠', text='结算优惠', commits=[ca], files=['price.py'])
    item_tax = dict(id='tax', group='税率', section='计算', text='更新税率', commits=[ca, cb], files=['tax.py'])
    item_c_only = dict(id='c_only', group='仅C', section='新文件', text='仅C新增', commits=[cc], files=['only_c.py'])
    item_multi = dict(id='multi_ac', group='多改', section='未全覆盖', text='只覆盖AC', commits=[ca, cc], files=['multi.py'])
    update(item_ac, item_abc, item_b, item_a, item_terms, item_tax, item_c_only, item_multi, head=cc)

    with sp.Popen([*cli, 'serve', '--port', '0'], cwd=repo, stdout=sp.PIPE, stderr=sp.DEVNULL, text=True) as process:
        try:
            server = urlsplit(process.stdout.readline().strip())

            p_rules_del = api('/api/diff?' + urlencode(dict(commit=ca, file='rules')))['diff']
            assert '-flat rate' in p_rules_del and 'rules/default.py' not in p_rules_del and 'RATE = 3' not in p_rules_del
            p_child_add = api('/api/diff?' + urlencode(dict(commit=ca, file='rules/default.py')))['diff']
            assert '+RATE = 3' in p_child_add and '-flat rate' not in p_child_add
            api('/api/comments', dict(item='', commit=ca, file='rules', line=14, end_line=14, quote='+RATE = 3', body='false'), 400)
            api('/api/comments', dict(item='', commit=ca, file='rules', quote='+RATE = 3', body='false'), 400)
            del_line = p_rules_del.split('\n').index('-flat rate') + 1
            good_del = api('/api/comments', dict(item='', commit=ca, file='rules', line=del_line, quote='-flat rate', body='ok'))
            assert (good_del['side'], good_del['source_line'], good_del['source_end']) == ('old', 1, 1)
            assert api('/api/file?' + urlencode(dict(commit=ca, file='rules'))) == {'content': None, 'binary': False, 'deleted': True}
            assert api('/api/file?' + urlencode(dict(commit=ca, file='rules/default.py'))) == {'content': 'RATE = 3\n', 'binary': False, 'deleted': False}

            p_rules_add = api('/api/diff?' + urlencode(dict(commit=cb, file='rules')))['diff']
            assert '+restored' in p_rules_add and 'rules/default.py' not in p_rules_add and 'RATE = 3' not in p_rules_add
            p_child_del = api('/api/diff?' + urlencode(dict(commit=cb, file='rules/default.py')))['diff']
            assert '-RATE = 3' in p_child_del and '+restored' not in p_child_del
            api('/api/comments', dict(item='', commit=cb, file='rules', quote='-RATE = 3', body='false rev'), 400)
            assert api('/api/file?' + urlencode(dict(commit=cb, file='rules'))) == {'content': 'restored\n', 'binary': False, 'deleted': False}
            assert api('/api/file?' + urlencode(dict(commit=cb, file='rules/default.py'))) == {'content': None, 'binary': False, 'deleted': True}

            st = api('/api/state')
            vf = st['versions']
            assert 'partial' not in st['reviewed']
            api('/api/reviewed', {'items': {'ac': vf['items']['ac']}, 'scope': []}, 400)
            api('/api/reviewed', {'items': {'ac': vf['items']['ac']}, 'scope': ['deadbeef']}, 400)
            api('/api/reviewed', {'items': {'ac': vf['items']['ac']}, 'scope': [fbase]}, 400)
            api('/api/reviewed', {'items': {'ac': vf['items']['ac']}, 'scope': [cb]}, 400)
            api('/api/reviewed', {'items': {'ac': 'stale'}, 'scope': [cc]}, 400)
            r = api('/api/reviewed', {
                'items': {'ac': vf['items']['ac']}, 'files': {}, 'scope': [cc], 'coverage': {'orders.py': cc},
            })
            assert 'ac' not in r['items'] and 'orders.py' not in r['files']
            assert r['partial'] == {'ac': {'version': vf['items']['ac'], 'commits': [cc]}}
            assert api('/api/state')['reviewed'] == r
            assert json.loads(run(*cli, 'status'))['reviewed'] == r
            api('/api/reviewed', {'items': {'abc': vf['items']['abc']}})
            r = api('/api/reviewed', {
                'items': {'ac': vf['items']['ac']}, 'files': {}, 'scope': [ca], 'coverage': {'orders.py': cc},
            })
            assert r['items']['ac'] == vf['items']['ac']
            assert r['files']['orders.py'] == cc
            assert 'partial' not in r and 'partial' not in api('/api/state')['reviewed']
            api('/api/reviewed', {'items': {'ac': None}, 'scope': [cc]}, 400)
            api('/api/reviewed', {'items': {'ac': None}, 'scope': [cc], 'expected': {'items': {'ac': 'stale'}}}, 400)
            r = api('/api/reviewed', {
                'items': {'ac': None}, 'scope': [cc], 'expected': {'items': {'ac': vf['items']['ac']}},
            })
            assert 'ac' not in r['items']
            assert r['partial'] == {'ac': {'version': vf['items']['ac'], 'commits': [ca]}}
            r = api('/api/reviewed', {
                'items': {'ac': None}, 'scope': [ca], 'expected': {'items': {'ac': vf['items']['ac']}},
            })
            assert 'ac' not in r['items'] and 'partial' not in r
            api('/api/reviewed', {'items': {'ac': vf['items']['ac']}, 'scope': [cc]})
            r = api('/api/reviewed', {'items': {'ac': vf['items']['ac']}})
            assert r['items']['ac'] == vf['items']['ac'] and 'partial' not in r
            api('/api/reviewed', {'items': {'ac': None}, 'scope': [cc], 'expected': {'items': {'ac': vf['items']['ac']}}})
            r = api('/api/reviewed', {'items': {'ac': None}, 'expected': {'items': {'ac': vf['items']['ac']}}})
            assert 'ac' not in r['items'] and 'partial' not in r
            # Retain manual partial across file-driven auto-completion & undo (both c-first and a-first)
            api('/api/reviewed', {'files': {'orders.py': None}, 'expected': {'files': {'orders.py': cc}}})
            for first_sha in (cc, ca):
                api('/api/reviewed', {'items': {'ac': vf['items']['ac']}, 'scope': [first_sha]})
                r = api('/api/reviewed', {'files': {'orders.py': cc}})
                assert r['items']['ac'] == vf['items']['ac'] and 'partial' not in r
                r = api('/api/reviewed', {'files': {'orders.py': None}, 'expected': {'files': {'orders.py': cc}}})
                assert 'ac' not in r['items']
                assert r['partial'] == {'ac': {'version': vf['items']['ac'], 'commits': [first_sha]}}
                assert api('/api/state')['reviewed'] == r
                api('/api/reviewed', {'items': {'ac': None}, 'expected': {'items': {'ac': vf['items']['ac']}}})
            # Cumulative coverage works in both A->C and C->A orders
            r = api('/api/reviewed', {'items': {'ac': vf['items']['ac']}, 'scope': [ca], 'coverage': {}})
            assert r['partial']['ac']['commits'] == [ca] and 'orders.py' not in r['files']
            r = api('/api/reviewed', {'items': {'ac': vf['items']['ac']}, 'scope': [cc], 'coverage': {'orders.py': cc}})
            assert r['items']['ac'] == vf['items']['ac'] and r['files']['orders.py'] == cc and 'partial' not in r
            api('/api/reviewed', {'items': {'ac': None}, 'files': {'orders.py': None},
                                  'expected': {'items': {'ac': vf['items']['ac']}, 'files': {'orders.py': cc}}})
            # Uncovered touch (commit B touched multi.py with no referencing item covering B) must NOT promote multi.py
            r = api('/api/reviewed', {'items': {'multi_ac': vf['items']['multi_ac']}, 'coverage': {'multi.py': cc}})
            assert r['items']['multi_ac'] == vf['items']['multi_ac'] and 'multi.py' not in r['files']

            api('/api/reviewed', {'items': {'ac': vf['items']['ac']}, 'scope': [ca]})
            update(dict(item_ac, text='合并两次订单修改（改版）'), head=cc)
            vf2 = api('/api/state')['versions']
            assert vf2['items']['ac'] != vf['items']['ac']
            r = api('/api/reviewed', {'items': {'ac': vf2['items']['ac']}, 'scope': [cc]})
            assert 'ac' not in r['items']
            assert r['partial']['ac'] == {'version': vf2['items']['ac'], 'commits': [cc]}

            api('/api/reviewed', {'items': {'terms': vf2['items']['terms']}})
            assert api('/api/state')['reviewed']['items']['terms'] == vf2['items']['terms']
            update(dict(item_terms, group='每笔订单结算时减三元。'), head=cc)
            vf3 = api('/api/state')['versions']
            assert vf3['items']['terms'] != vf2['items']['terms']
            assert api('/api/state')['reviewed']['items']['terms'] != vf3['items']['terms']
            api('/api/reviewed', {'items': {'terms': vf3['items']['terms']}})
            update(dict(item_terms, group='每笔订单结算时减三元。', section='满减'), head=cc)
            vf4 = api('/api/state')['versions']
            assert vf4['items']['terms'] != vf3['items']['terms']
            assert api('/api/state')['reviewed']['items']['terms'] != vf4['items']['terms']

            api('/api/reviewed', {'files': {'tax.py': cb}})
            assert api('/api/state')['reviewed']['items']['tax'] == vf4['items']['tax']
            api('/api/reviewed', {'files': {'tax.py': None}}, 400)
            api('/api/reviewed', {'files': {'tax.py': None}, 'expected': {'files': {'tax.py': ca}}}, 400)
            api('/api/reviewed', {'items': {'tax': None}, 'expected': {'items': {'tax': 'old-token'}}}, 400)
            kept = api('/api/state')['reviewed']
            assert kept['files']['tax.py'] == cb and kept['items']['tax'] == vf4['items']['tax']
            undone = api('/api/reviewed', {'files': {'tax.py': None}, 'expected': {'files': {'tax.py': cb}}})
            assert 'tax.py' not in undone['files'] and 'tax' not in undone['items']

            api('/api/reviewed', {'items': {'abc': None}, 'expected': {'items': {'abc': vf4['items']['abc']}}})
            api('/api/reviewed', {'items': {'abc': vf4['items']['abc']}, 'scope': [ca]})
            run(*cli, 'init', '--base', ca, '--head', 'HEAD', '--title', 'Fixes narrowed')
            vn = api('/api/state')['versions']
            api('/api/reviewed', {'items': {'abc': vn['items']['abc']}, 'scope': [ca]}, 400)
            api('/api/reviewed', {'items': {'a_only': vn['items']['a_only']}, 'scope': [cb]}, 400)
            r = api('/api/reviewed', {'items': {'abc': vn['items']['abc']}, 'scope': [cb]})
            assert 'abc' not in r['items']
            assert r['partial']['abc'] == {'version': vn['items']['abc'], 'commits': [cb]}
            r = api('/api/reviewed', {'items': {'abc': vn['items']['abc']}, 'scope': [cc]})
            assert r['items']['abc'] == vn['items']['abc'] and 'abc' not in r.get('partial', {})

            # 7) Contraction [A,B,C] -> [B,C] after manual C counts complete only while [C] active; expanding restores partial C
            run(*cli, 'init', '--base', fbase, '--head', 'HEAD', '--title', 'Fixes full')
            vfull = api('/api/state')['versions']
            api('/api/reviewed', {
                'items': {'ac': None, 'abc': None, 'b_only': None, 'c_only': None},
                'files': {'orders.py': None, 'only_c.py': None},
                'expected': {
                    'items': {k: vfull['items'][k] for k in ('ac', 'abc', 'b_only', 'c_only')},
                    'files': {'orders.py': cc, 'only_c.py': cc},
                },
            })
            api('/api/reviewed', {'items': {'ac': vfull['items']['ac']}, 'scope': [cc]})
            api('/api/reviewed', {'items': {'b_only': vfull['items']['b_only']}})
            run(*cli, 'init', '--base', ca, '--head', 'HEAD', '--title', 'Fixes contracted')
            st_con = api('/api/state')
            assert st_con['reviewed']['items']['ac'] == st_con['versions']['items']['ac']
            assert st_con['reviewed']['items']['b_only'] == st_con['versions']['items']['b_only']
            assert 'partial' not in st_con['reviewed']
            run(*cli, 'init', '--base', fbase, '--head', 'HEAD', '--title', 'Fixes re-expanded')
            st_exp = api('/api/state')
            assert 'ac' not in st_exp['reviewed']['items']
            assert st_exp['reviewed']['partial'] == {'ac': {'version': vfull['items']['ac'], 'commits': [cc]}}
            assert st_exp['reviewed']['items']['b_only'] == vfull['items']['b_only']

            # 8) Narrow [B,C] unfiltered mark + coverage -> expand [A,B,C]: A must NOT become marked or hidden (topic or file tree)
            api('/api/reviewed', {'items': {'ac': None}, 'expected': {'items': {'ac': vfull['items']['ac']}}})
            run(*cli, 'init', '--base', ca, '--head', 'HEAD', '--title', 'Fixes narrow')
            vn2 = api('/api/state')['versions']
            api('/api/reviewed', {'items': {'abc': vn2['items']['abc']}})
            r = api('/api/reviewed', {'items': {'ac': vn2['items']['ac']}, 'files': {}, 'coverage': {'orders.py': cc}})
            assert r['items']['ac'] == vn2['items']['ac'] and r['files']['orders.py'] == cc and 'partial' not in r
            r_unrel = api('/api/reviewed', {'items': {'c_only': vn2['items']['c_only']}, 'coverage': {'only_c.py': cc}})
            assert r_unrel['items']['c_only'] == vn2['items']['c_only'] and r_unrel['files']['only_c.py'] == cc
            run(*cli, 'init', '--base', fbase, '--head', 'HEAD', '--title', 'Fixes expanded from narrow')
            st_exp2 = api('/api/state')
            assert 'ac' not in st_exp2['reviewed']['items'] and 'abc' not in st_exp2['reviewed']['items']
            assert st_exp2['reviewed']['partial']['ac'] == {'version': vfull['items']['ac'], 'commits': [cc]}
            assert st_exp2['reviewed']['partial']['abc'] == {'version': vfull['items']['abc'], 'commits': [cb, cc]}
            assert 'orders.py' not in st_exp2['reviewed']['files']
            assert st_exp2['reviewed']['items']['c_only'] == vfull['items']['c_only']
            assert st_exp2['reviewed']['files']['only_c.py'] == cc
            # Direct full file review on expanded range auto-completes ac and undoing restores manual partial [C]
            r = api('/api/reviewed', {'files': {'orders.py': cc}})
            assert r['items']['ac'] == vfull['items']['ac'] and r['files']['orders.py'] == cc and 'partial' not in r
            r = api('/api/reviewed', {'files': {'orders.py': None}, 'expected': {'files': {'orders.py': cc}}})
            assert 'ac' not in r['items'] and 'orders.py' not in r['files']
            assert r['partial']['ac'] == {'version': vfull['items']['ac'], 'commits': [cc]}
            # Completing A via scope with coverage now covers all active touches [A,C] and promotes both items & orders.py
            api('/api/reviewed', {'items': {'abc': vfull['items']['abc']}, 'scope': [ca]})
            r = api('/api/reviewed', {'items': {'ac': vfull['items']['ac']}, 'scope': [ca], 'coverage': {'orders.py': cc}})
            assert r['items']['ac'] == vfull['items']['ac'] and r['files']['orders.py'] == cc and 'partial' not in r

            # 9) Direct file check on narrow [B,C] must NOT hide older commit A after expansion (neither file nor derived item),
            #    and direct undo must still preserve prior manual partial
            api('/api/reviewed', {
                'items': {'ac': None, 'abc': None},
                'files': {'orders.py': None},
                'expected': {
                    'items': {'ac': vfull['items']['ac'], 'abc': vfull['items']['abc']},
                    'files': {'orders.py': cc},
                },
            })
            api('/api/reviewed', {'items': {'ac': vfull['items']['ac']}, 'scope': [cc]})
            run(*cli, 'init', '--base', ca, '--head', 'HEAD', '--title', 'Fixes narrow direct')
            r_dir_n = api('/api/reviewed', {'files': {'orders.py': cc}})
            assert r_dir_n['files']['orders.py'] == cc
            assert r_dir_n['items']['ac'] == vfull['items']['ac'] and r_dir_n['items']['abc'] == vfull['items']['abc']
            assert 'partial' not in r_dir_n
            run(*cli, 'init', '--base', fbase, '--head', 'HEAD', '--title', 'Fixes expand after direct')
            st_dir_e = api('/api/state')
            assert 'orders.py' not in st_dir_e['reviewed']['files']
            assert 'abc' not in st_dir_e['reviewed']['items'] and 'ac' not in st_dir_e['reviewed']['items']
            assert st_dir_e['reviewed']['partial'] == {'ac': {'version': vfull['items']['ac'], 'commits': [cc]}}
            # Now direct file check on expanded [A,B,C] marks orders.py + auto-completes ac/abc, and undo restores manual C
            r_dir_f = api('/api/reviewed', {'files': {'orders.py': cc}})
            assert r_dir_f['files']['orders.py'] == cc and r_dir_f['items']['ac'] == vfull['items']['ac']
            assert r_dir_f['items']['abc'] == vfull['items']['abc'] and 'partial' not in r_dir_f
            r_dir_u = api('/api/reviewed', {'files': {'orders.py': None}, 'expected': {'files': {'orders.py': cc}}})
            assert 'orders.py' not in r_dir_u['files'] and 'abc' not in r_dir_u['items'] and 'ac' not in r_dir_u['items']
            assert r_dir_u['partial'] == {'ac': {'version': vfull['items']['ac'], 'commits': [cc]}}
        finally:
            process.terminate()

    def legacy_hash(it, fvers):
        return sha256(json.dumps([it['text'], it['commits'], [(p, fvers.get(p)) for p in it['files']]]).encode()).hexdigest()

    cli[-1] = 'legacy-v2'
    it_same = dict(id='same', group='每笔订单结算时减一元。', section='优惠', text='保留', commits=[ca], files=['price.py'])
    it_auto = dict(id='auto', group='自动', section='区', text='自动项', commits=[cb], files=['doc.md'])
    it_stale = dict(id='stale', group='过期', section='区', text='过期项', commits=[ca], files=['doc.md'])
    fvers_cur = {'price.py': ca, 'doc.md': cb, 'orders.py': cc, 'tax.py': cb}
    fvers_old = {'price.py': ca, 'doc.md': ca}
    h_same = legacy_hash(it_same, fvers_cur)
    h_auto = legacy_hash(it_auto, fvers_cur)
    h_stale = legacy_hash(it_stale, fvers_old)
    mig_rec = dict(
        source=dict(repo=str(repo), base=fbase, head='HEAD', title='Mig', pr=None),
        items=[it_same, it_auto, it_stale],
        reviewed=dict(items={'same': h_same, 'auto': h_auto, 'stale': h_stale}, files={'doc.md': cb}),
        auto_reviewed={'auto': h_auto},
        comments=[
            dict(id=1, item='same', commit=ca, body='unchanged', item_text='保留', item_version=h_same, resolved=False, created='2025-01-01T00:00:00Z'),
            dict(id=2, item='stale', commit=ca, body='stale', item_text='过期项', item_version=h_stale, resolved=False, created='2025-01-01T00:00:00Z'),
        ],
    )
    mig_db = repo / '.git/show-me-change/legacy-v2.sqlite3'
    db = sqlite3.connect(mig_db)
    with db:
        db.execute('CREATE TABLE review (id INTEGER PRIMARY KEY, data TEXT)')
        db.execute('INSERT INTO review VALUES (1, ?)', (json.dumps(mig_rec),))
    db.close()
    mig_st = json.loads(run(*cli, 'status'))
    assert mig_st['reviewed']['items']['same'] == mig_st['versions']['items']['same']
    assert mig_st['reviewed']['items']['auto'] == mig_st['versions']['items']['auto']
    assert mig_st['reviewed']['items']['stale'] == h_stale != mig_st['versions']['items']['stale']
    assert mig_st['comments'][0]['item_version'] == mig_st['versions']['items']['same'] and not mig_st['comments'][0]['outdated']
    assert mig_st['comments'][1]['item_version'] == h_stale and mig_st['comments'][1]['outdated']
    with sp.Popen([*cli, 'serve', '--port', '0'], cwd=repo, stdout=sp.PIPE, stderr=sp.DEVNULL, text=True) as process:
        try:
            server = urlsplit(process.stdout.readline().strip())
            r = api('/api/reviewed', {'files': {'doc.md': None}, 'expected': {'files': {'doc.md': cb}}})
            assert 'auto' not in r['items'] and r['items']['same'] == mig_st['versions']['items']['same']
        finally:
            process.terminate()
    cli[-1] = 'legacy-direct-update'
    db = sqlite3.connect(repo / '.git/show-me-change/legacy-direct-update.sqlite3')
    with db:
        db.execute('CREATE TABLE review (id INTEGER PRIMARY KEY, data TEXT)')
        db.execute('INSERT INTO review VALUES (1, ?)', (json.dumps(mig_rec),))
    db.close()
    update(dict(it_same, group='每笔订单结算时减三元。'), head=cc)
    dir_st = json.loads(run(*cli, 'status'))
    assert dir_st['reviewed']['items']['same'] != dir_st['versions']['items']['same']
    assert dir_st['comments'][0]['outdated']

    git('switch', '-q', 'topic')
    assert not git('status', '--porcelain')
    print('show-me-change: CLI + HTTP OK')
PY
