#!/usr/bin/env python3
"""Opt-in live Sparkle installation acceptance. Creates/removes one uniquely named
fixture in real Application Support to verify production StorageService reload.
Never overwrites user history or an installed /Applications bundle.
Usage: live-upgrade.py WORKSPACE CANDIDATE_DIR SPARKLE_CLI PROBE SIGN_UPDATE
WORKSPACE must be a dedicated temporary directory; requires a macOS GUI session.
"""
import functools
import hashlib
import http.server
import json
import os
from pathlib import Path
import plistlib
import shutil
import subprocess
import sys
import tempfile
import threading
import time
import uuid
import xml.etree.ElementTree as ET

work, candidate, cli, probe, signer = map(lambda x: Path(x).resolve(), sys.argv[1:])
identity = os.environ['DEVELOPER_ID_APPLICATION']
account = os.environ.get('SPARKLE_KEY_ACCOUNT', 'com.diskhog.DiskHog')
work.mkdir(parents=True, exist_ok=True)
server_dir = work / 'http'
server_dir.mkdir()
install_dir = work / 'Installed Apps'
install_dir.mkdir()
app = install_dir / 'DiskHog.app'
logs = work / 'logs'
logs.mkdir()
results = []


def run(*args, **kwargs):
    return subprocess.run([str(a) for a in args], check=True, text=True, **kwargs)


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def info():
    return plistlib.loads((app / 'Contents/Info.plist').read_bytes())


def wait_for(predicate, timeout=30):
    end = time.monotonic() + timeout
    while time.monotonic() < end:
        value = predicate()
        if value:
            return value
        time.sleep(0.5)
    raise RuntimeError('Acceptance wait timed out')


def pids():
    return run(probe, 'pids', app, capture_output=True).stdout.strip()


def record(name, **details):
    results.append({'check': name, 'passed': True, **details})
    (work / 'results.json').write_text(json.dumps(results, indent=2) + '\n')
    print('PASS:', name, flush=True)


request_log = (work / 'http-requests.log').open('w')
class Handler(http.server.SimpleHTTPRequestHandler):
    def log_message(self, pattern, *args):
        request_log.write((pattern % args) + '\n')
        request_log.flush()

server = http.server.ThreadingHTTPServer(('127.0.0.1', 0), functools.partial(Handler, directory=str(server_dir)))
threading.Thread(target=server.serve_forever, daemon=True).start()
base = f'http://127.0.0.1:{server.server_port}'
source_feed = (candidate / 'appcast.xml').read_text()
enclosure = ET.fromstring(source_feed).find('./channel/item/enclosure')
zip_name = enclosure.get('url').rsplit('/', 1)[1]
zip_path = candidate / zip_name
assert digest(zip_path) == '22f8ec638160f3a8479ddc4987175ccb30545626b2ac75c0c781e6ffc5913294', 'Not the reviewed 1.1.0 candidate'
shutil.copy2(zip_path, server_dir / zip_name)
for name, archive in [('appcast.xml', zip_name), ('retry.xml', 'retry.zip'), ('bad-archive.xml', 'bad.zip')]:
    path = server_dir / name
    path.write_text(source_feed.replace(enclosure.get('url'), base + '/' + archive))
    run(signer, '--account', account, path, stdout=subprocess.DEVNULL)
(server_dir / 'bad-feed.xml').write_text((server_dir / 'appcast.xml').read_text().replace('<sparkle:version>2</sparkle:version>', '<sparkle:version>9</sparkle:version>'))
bad_zip = bytearray(zip_path.read_bytes()); bad_zip[128] ^= 1
(server_dir / 'bad.zip').write_bytes(bad_zip)
run('ditto', '-x', '-k', zip_path, install_dir)
plist = info()
plist.update(CFBundleVersion='1', CFBundleShortVersionString='1.0.99', SUEnableAutomaticChecks=False,
             SUDefaultsDomain='com.diskhog.upgrade-acceptance.' + work.name)
(app / 'Contents/Info.plist').write_bytes(plistlib.dumps(plist))
run('codesign', '--force', '--sign', identity, '--options', 'runtime', '--timestamp', app)
run('codesign', '--verify', '--deep', '--strict', app)
old_binary_hash = digest(app / 'Contents/MacOS/DiskHog')


def update(name, feed, expected=None, probing=False, target=app):
    args = [cli, target, '--probe' if probing else '--check-immediately', '--feed-url', feed, '--user-agent-name', 'DiskHog Upgrade Acceptance', '--verbose']
    with (logs / (name + '.log')).open('w') as output:
        result = subprocess.run([str(a) for a in args], stdout=output, stderr=subprocess.STDOUT, timeout=150)
    if expected is not None:
        assert result.returncode == expected, (name, result.returncode, (logs / (name + '.log')).read_text())
    return result.returncode


fixture = None
fixture_bytes = None
try:
    record('new version detected', exit=update('probe-old', base + '/appcast.xml', expected=0, probing=True))
    for name, feed in [('tampered feed rejected', 'bad-feed.xml'), ('download failure preserved old app', 'retry.xml'), ('tampered archive rejected', 'bad-archive.xml')]:
        code = update(feed, base + '/' + feed)
        assert code not in (0, 4), (name, code)
        assert info()['CFBundleVersion'] == '1'
        assert digest(app / 'Contents/MacOS/DiskHog') == old_binary_hash
        output = (logs / (feed + '.log')).read_text()
        if feed == 'retry.xml':
            assert 'GET /retry.zip HTTP/1.1\" 404' in (work / 'http-requests.log').read_text(), output
        elif feed == 'bad-feed.xml':
            assert 'improperly signed' in output, output
        else:
            assert 'improperly signed' in output, output
        record(name, exit=code)
        # Sparkle's failed installer exits asynchronously; do not mistake its teardown for a download failure.
        time.sleep(3)

    # Real on-disk production-history fixture; unique name, exclusive create and hash-guarded cleanup.
    history = Path.home() / 'Library/Application Support/DiskHog'
    history.mkdir(parents=True, exist_ok=True)
    existing = {str(p): digest(p) for p in history.glob('*.json')}
    fixture_id = str(uuid.uuid4()).upper()
    fixture = history / ('upgrade-acceptance-' + fixture_id + '.json')
    fixture_bytes = json.dumps({'id': fixture_id, 'date': time.strftime('%Y-%m-%dT%H:%M:%SZ', time.gmtime()),
                               'totalSize': 123456789, 'availableSize': 987654321, 'topItems': []}, sort_keys=True).encode()
    with fixture.open('xb') as stream:
        stream.write(fixture_bytes)
    run(probe, 'history', fixture_id, stdout=(logs / 'history-before.log').open('w'))
    # Only the dedicated copy is launched; the menu remains closed, no interactive scan starts.
    run('open', '-n', app)
    old_pid = wait_for(pids)
    record('signed lower-version fixture launched', version='1.0.99', build='1', pid=old_pid)
    shutil.copy2(zip_path, server_dir / 'retry.zip')
    update('retry-install', base + '/retry.xml', expected=0)
    wait_for(lambda: info()['CFBundleVersion'] == '2')
    new_pid = wait_for(lambda: (value if (value := pids()) and value != old_pid else None))
    assert info()['CFBundleShortVersionString'] == '1.1.0'
    run('codesign', '--verify', '--deep', '--strict', app)
    run('xcrun', 'stapler', 'validate', app, stdout=(logs / 'stapler.log').open('w'))
    run('spctl', '-a', '-vv', '-t', 'execute', app, stderr=(logs / 'gatekeeper.log').open('w'))
    # Compare every byte and symlink to an extraction of the original reviewed archive.
    reference = work / 'reference'
    run('ditto', '-x', '-k', zip_path, reference)
    reference_app = reference / 'DiskHog.app'
    def contents(root):
        return {str(p.relative_to(root)): ('link:' + os.readlink(p) if p.is_symlink() else digest(p))
                for p in root.rglob('*') if p.is_symlink() or p.is_file()}
    assert contents(app) == contents(reference_app), 'Installed bundle differs from reviewed archive'
    record('real download, replacement and relaunch', oldPID=old_pid, newPID=new_pid,
           installedVersion='1.1.0', installedBuild='2', archiveSHA256=digest(zip_path), installedBundleMatchesArchive=True)
    assert fixture.read_bytes() == fixture_bytes
    assert all(Path(p).exists() and digest(Path(p)) == h for p, h in existing.items())
    run(probe, 'history', fixture_id, stdout=(logs / 'history-after.log').open('w'))
    record('history bytes and production decoder preserved', fixtureSHA256=hashlib.sha256(fixture_bytes).hexdigest(), existingFiles=len(existing))
    update('no-update', base + '/appcast.xml', expected=4, probing=True)
    record('current version reports no update', exit=4)
finally:
    run(probe, 'stop', app, capture_output=True)
    if fixture is not None and fixture.exists() and fixture.read_bytes() == fixture_bytes:
        fixture.unlink()
    server.shutdown()
    request_log.close()
print('ACCEPTANCE COMPLETE:', work, flush=True)
