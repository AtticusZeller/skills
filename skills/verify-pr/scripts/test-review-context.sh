#!/usr/bin/env bash
set -euo pipefail

script_dir=$(cd "$(dirname "$0")" && pwd)
python3 - "$script_dir/review_context.py" <<'PY'
import os, re, shutil, subprocess, sys
from pathlib import Path
from tempfile import TemporaryDirectory

script = Path(sys.argv[1])
roles = {
    'architecture': ['principle-boundary-discipline', 'principle-minimize-reader-load',
                     'principle-subtract-before-you-add', 'principle-migrate-callers-then-delete-legacy-apis'],
    'correctness': ['principle-test-behavior-not-implementation'],
    'contract': ['repo-docs', 'neat-freak', 'technical-writing', 'unslop'],
    'challenger': [],
}


def load(entry, role, error=None):
    result = subprocess.run([entry, 'load', '--role', role], cwd=tmp, capture_output=True, text=True)
    if error:
        assert result.returncode == 2 and not result.stdout and error in result.stderr, result
        return
    assert result.returncode == 0, result.stderr
    return result.stdout


def paths(output):
    return [Path(p) for p in re.findall(r'^### Source: (.+)$', output, re.M)]


def skill(root, name, body, requires=None):
    path = root / name / 'SKILL.md'
    path.parent.mkdir(parents=True, exist_ok=True)
    deps = f'metadata:\n  requires: {requires}\n' if requires else ''
    path.write_text(f'---\nname: {name}\n{deps}---\n{body}\n')
    return path


with TemporaryDirectory() as folder:
    tmp = Path(folder)
    os.environ['HOME'] = str(tmp / 'home')
    external = Path.home() / '.agents/skills'
    standalone = tmp / "reviewer's skills"
    package = standalone / 'verify-pr'
    shutil.copytree(script.parents[1], package)
    installed = package / 'scripts' / script.name
    link = tmp / 'alias'
    link.symlink_to(installed)
    for names in roles.values():
        for name in names:
            skill(external, name, f'External {name}')
            skill(standalone, name, f'Sibling {name}')
    assert not (standalone / 'coordinate').exists()
    for entry in (script, installed, link):
        root = entry.resolve().parents[2]
        lenses = root / 'verify-pr/references/review-lenses.md'
        for role, names in roles.items():
            output = load(entry, role)
            deps = [(external if entry == script and name != 'repo-docs' else root) / name / 'SKILL.md'
                    for name in names]
            assert paths(output) == [lenses, *deps], paths(output)
            assert '# Read-only review lenses' in output and '## Internal return only' in output
            assert all((f'## {name.capitalize()}\n' in output) == (role == name) for name in roles)
            assert not re.search(r'^### Source: .+\n---\n', output, re.M) and 'requires-' not in output
            for path in deps:
                assert output.count(path.read_text().split('\n---\n', 1)[1]) == 1

    load(installed, 'owner', 'invalid choice')
    lenses.write_text('''---
metadata:
  requires: shared
  requires-contract: missing-dependency
  requires-challenger: local
---
Shared instructions
## Contract
Check rules
## Challenger
Check claims
## Internal return only
Return
''')
    shared = skill(standalone, 'shared', 'Shared body', 'nested local nested')
    local = skill(standalone, 'local', 'Local body', 'shared')
    body = '```yaml\n---\nmetadata:\n  requires: not-a-dependency\n---\n```'
    nested = skill(standalone, 'nested', body, 'shared nested')
    output = load(link, 'challenger')
    assert paths(output) == [lenses, shared, local, nested] and body in output
    assert 'Check claims' in output and 'Check rules' not in output and 'missing-dependency' not in output
    skill(external, 'missing-dependency', 'Wrong fallback')
    load(link, 'contract', str(standalone / 'missing-dependency/SKILL.md'))
    load(link, 'correctness', 'Correctness')
    for content, error in [('---\nmetadata:\n', 'unterminated'), ('---\nname: test\n---\n ', 'empty'),
                           ('---\nmetadata:\n  requires: ../escape\n---\nBody', 'invalid requires')]:
        nested.write_text(content)
        load(link, 'challenger', error)
    for value in ['local\n    nested', 'local\n  requires: nested']:
        skill(standalone, 'nested', body, value)
        load(link, 'challenger', 'invalid requires')
    lenses.write_text('Intro\n## Challenger\nCheck claims\n## Internal return only\n  ')
    load(link, 'challenger', 'Internal return only')
PY
printf '[PASS] review context: repository, standalone without coordinate, symlink and failure paths\n'
