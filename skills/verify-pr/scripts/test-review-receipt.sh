#!/usr/bin/env bash
set -euo pipefail

script_dir=$(cd "$(dirname "$0")" && pwd)
python3 - "$script_dir/review-receipt.py" <<'PY'
import json
import os
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from tempfile import TemporaryDirectory

sha = '0123456789abcdef0123456789abcdef01234567'
other = 'fedcba9876543210fedcba9876543210fedcba98'
roles = ('architecture', 'correctness', 'contract')
evidence = 'export.py:7\nexcept ArithmeticError'
finding = 'Invalid amounts silently become zero — e.g. abc'


def run(*args, head=sha, errors=()):
    result = subprocess.run([sys.executable, sys.argv[1], *args, '--head-sha', head],
                            capture_output=True, text=True)
    if errors:
        assert result.returncode and not result.stdout, result
        assert all(error in result.stderr for error in errors), result.stderr
    else:
        assert result.returncode == 0, result.stderr
        if args[0] in ('review', 'challenge'):
            assert result.stdout.strip() == 'Review receipt saved.', result.stdout
    return result.stdout.strip()


with TemporaryDirectory() as root:
    os.environ['TMPDIR'] = root
    run('init', head='bad', errors=('--head-sha',))
    directory = Path(run('init'))
    second = Path(run('init'))
    assert second != directory and directory.parent == Path(root)
    assert not directory.stat().st_mode & 0o077
    review = ('review', '--dir', directory, '--coverage', 'Export errors',
              '--evidence', evidence, '--gaps', 'None.')
    collect = ('collect', '--dir', directory)
    run(*review, '--role', 'correctness', errors=('--findings',))
    run(*review, '--role', 'lead', '--findings', 'None.', errors=('--role',))
    run(*review, '--role', 'correctness', '--findings', ' ', errors=('findings',))
    run(*review, '--role', 'correctness', '--findings', finding, head=other, errors=('SHA',))
    run(*collect, '--roles', *roles, errors=roles)

    def submit(role):
        text = finding if role == 'correctness' else 'None.'
        run(*review, '--role', role, '--findings', text)

    with ThreadPoolExecutor(max_workers=3) as pool:
        list(pool.map(submit, roles))
    reports = json.loads(run(*collect, '--roles', *roles))
    assert set(reports) == set(roles)
    run(*review, '--role', 'correctness', '--findings', ' ', errors=('findings',))
    assert json.loads(run(*collect, '--roles', *roles)) == reports
    assert reports['correctness'] == dict(head_sha=sha, role='correctness', coverage='Export errors',
                                          evidence=evidence, gaps='None.', findings=finding)
    run('collect', '--dir', second, '--roles', *roles, errors=roles)
    run(*collect, '--roles', 'contract', head=other, errors=('SHA',))
    run(*collect, errors=('--roles',))

    (directory / 'architecture.json').write_text('{')
    (directory / 'contract.json').write_text(json.dumps(reports['correctness']))
    run(*collect, '--roles', *roles, errors=('architecture', 'contract'))
    assert json.loads(run(*collect, '--roles', 'correctness')) == {'correctness': reports['correctness']}
    for change in [dict(head_sha=other), dict(evidence=' '), dict(coverage=None), dict(extra='x')]:
        (directory / 'correctness.json').write_text(json.dumps({**reports['correctness'], **change}))
        run(*collect, '--roles', 'correctness', errors=('correctness',))
    submit('correctness')
    assert json.loads(run(*collect, '--roles', 'correctness'))['correctness'] == reports['correctness']

    challenge = ('challenge', '--dir', directory, '--finding', finding, '--evidence', evidence)
    run(*challenge, '--finding-id', '../bad', '--conclusion', 'confirmed', errors=('--finding-id',))
    run(*challenge, '--finding-id', '1', '--conclusion', 'PASS', errors=('--conclusion',))
    outcomes = ('confirmed', 'disproved', 'out-of-scope', 'unresolved')
    for index, outcome in enumerate(outcomes, 1):
        run(*challenge, '--finding-id', str(index), '--conclusion', outcome)
    results = json.loads(run(*collect, '--finding-ids', '1', '2', '3', '4'))
    assert [results[f'challenge-{n}']['conclusion'] for n in range(1, 5)] == list(outcomes)
    assert results['challenge-1']['finding'] == finding
    run(*collect, '--finding-ids', '1', '5', errors=('challenge-5',))
    for change in [dict(finding_id='2'), dict(conclusion='PASS')]:
        (directory / 'challenge-1.json').write_text(json.dumps({**results['challenge-1'], **change}))
        run(*collect, '--finding-ids', '1', errors=('challenge-1',))
PY
printf '[OK] review receipts\n'
