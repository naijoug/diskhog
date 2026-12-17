#!/usr/bin/env python3
"""Record/verify candidate integrity and upload a draft to the personal release repo."""
from datetime import datetime
import hashlib
import json
import os
from pathlib import Path
import plistlib
import re
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET

REPOSITORY = 'naijoug/diskhog'
SPARKLE = '{http://www.andymatuschak.org/xml-namespaces/sparkle}'
ROOT = Path(__file__).resolve().parents[2]


def run(*args):
    return subprocess.check_output(args, text=True).strip()


def sha256(path):
    with path.open('rb') as stream:
        return hashlib.file_digest(stream, 'sha256').hexdigest() if hasattr(hashlib, 'file_digest') else hashlib.sha256(stream.read()).hexdigest()


def valid_build(version, build):
    if not isinstance(build, str):
        return False
    parts = tuple(int(part) for part in version.split('.'))
    if parts < (1, 3, 0):
        return bool(re.fullmatch(r'[1-9]\d*', build))
    if not re.fullmatch(r'[1-9]\d{9}', build):
        return False
    try:
        datetime.strptime(build, '%y%m%d%H%M')
        return True
    except ValueError:
        return False


def verify(folder):
    metadata = json.loads((folder / 'release-metadata.json').read_text())
    version, build = metadata['version'], metadata['build']
    if not re.fullmatch(r'\d+\.\d+\.\d+', version) or not valid_build(version, build):
        raise ValueError('Invalid version/build')
    if metadata['repository'] != REPOSITORY:
        raise ValueError('Unexpected release owner/repository')
    names = {f'DiskHog-{version}.zip', f'DiskHog-{version}.dmg', 'appcast.xml', 'RELEASE_NOTES.md', 'release-metadata.json'}
    sums = {}
    for line in (folder / 'SHA256SUMS').read_text().splitlines():
        digest, name = line.split('  ', 1)
        if name in sums or Path(name).name != name or not re.fullmatch(r'[a-f0-9]{64}', digest):
            raise ValueError('Unsafe checksum manifest')
        sums[name] = digest
    if set(sums) != names:
        raise ValueError('Missing or unexpected release assets')
    for name, digest in sums.items():
        if sha256(folder / name) != digest:
            raise ValueError(f'Checksum mismatch: {name}')
    items = ET.parse(folder / 'appcast.xml').findall('./channel/item')
    if len(items) != 1:
        raise ValueError('Candidate feed must contain exactly one release')
    item = items[0]
    if item.findtext(SPARKLE + 'version') != build or item.findtext(SPARKLE + 'shortVersionString') != version:
        raise ValueError('Feed version does not match candidate')
    enclosure = item.find('enclosure')
    expected_url = f'https://github.com/{REPOSITORY}/releases/download/v{version}/DiskHog-{version}.zip'
    if enclosure is None or enclosure.get('url') != expected_url:
        raise ValueError('Feed download URL does not match candidate')
    if not enclosure.get(SPARKLE + 'edSignature') or int(enclosure.get('length', 0)) != (folder / f'DiskHog-{version}.zip').stat().st_size:
        raise ValueError('Missing signature or incorrect archive length')
    return metadata, sorted(names | {'SHA256SUMS'})


def record(folder, app):
    with (app / 'Contents/Info.plist').open('rb') as stream:
        info = plistlib.load(stream)
    metadata = {
        'repository': REPOSITORY,
        'version': info['CFBundleShortVersionString'],
        'build': info['CFBundleVersion'],
        'sourceCommit': run('git', '-C', str(ROOT), 'rev-parse', 'HEAD'),
        'workingTreeDirty': bool(run('git', '-C', str(ROOT), 'status', '--porcelain')),
        'architectures': ['arm64', 'x86_64'],
        'publicUpdateKey': info['SUPublicEDKey'],
    }
    # Hash all actual source inputs, including uncommitted/new files, without publishing source.
    inputs = sorted(p for p in (ROOT / 'DiskHog').rglob('*') if p.is_file() and
                    p.suffix in {'.swift', '.plist', '.entitlements', '.pbxproj', '.resolved', '.sh', '.py'} and
                    not {'build', 'dist', 'xcuserdata', '__pycache__'}.intersection(p.relative_to(ROOT).parts))
    source_hash = hashlib.sha256()
    for path in inputs:
        source_hash.update((str(path.relative_to(ROOT)) + '\0' + sha256(path) + '\n').encode())
    metadata['sourceInputsSHA256'] = source_hash.hexdigest()
    (folder / 'release-metadata.json').write_text(json.dumps(metadata, indent=2) + '\n')
    names = [f"DiskHog-{metadata['version']}.zip", f"DiskHog-{metadata['version']}.dmg", 'appcast.xml', 'RELEASE_NOTES.md', 'release-metadata.json']
    (folder / 'SHA256SUMS').write_text(''.join(f'{sha256(folder / n)}  {n}\n' for n in sorted(names)))


def draft(folder):
    metadata, names = verify(folder)
    # Account routing is deliberately explicit; never infer an owner from a default login.
    if run('gh', 'api', 'user', '--jq', '.login') != 'naijoug':
        raise ValueError('GitHub login must be naijoug')
    repo = json.loads(run('gh', 'api', f'repos/{REPOSITORY}'))
    if repo['full_name'] != REPOSITORY or repo['private'] or not repo['permissions']['push']:
        raise ValueError('Expected writable public naijoug/diskhog repository')
    releases = sum(json.loads(run('gh', 'api', '--paginate', '--slurp', f'repos/{REPOSITORY}/releases?per_page=100')), [])
    tag = 'v' + metadata['version']
    existing = next((r for r in releases if r['tag_name'] == tag), None)
    if existing and not existing['draft']:
        raise ValueError('Published releases are immutable; use a higher version and build')
    # Verify all public stable build numbers. A network/auth error must stop publication.
    for release in releases:
        if release['draft'] or release['prerelease']:
            continue
        with tempfile.TemporaryDirectory() as temporary:
            subprocess.run(['gh', 'release', 'download', release['tag_name'], '--repo', REPOSITORY,
                            '--pattern', 'release-metadata.json', '--dir', temporary], check=True)
            previous = json.loads((Path(temporary) / 'release-metadata.json').read_text())
            if int(previous['build']) >= int(metadata['build']):
                raise ValueError('Build number must increase beyond every published stable build')
    if not existing:
        subprocess.run(['gh', 'release', 'create', tag, '--repo', REPOSITORY, '--draft',
                        '--title', 'DiskHog ' + metadata['version'], '--notes-file', str(folder / 'RELEASE_NOTES.md')], check=True)
    # The candidate was already verified. Upload feed last. Never make the release public here.
    first = [str(folder / name) for name in names if name != 'appcast.xml']
    subprocess.run(['gh', 'release', 'upload', tag, '--repo', REPOSITORY, '--clobber', *first], check=True)
    subprocess.run(['gh', 'release', 'upload', tag, '--repo', REPOSITORY, '--clobber', str(folder / 'appcast.xml')], check=True)
    print(run('gh', 'release', 'view', tag, '--repo', REPOSITORY, '--json', 'url', '--jq', '.url'))


if __name__ == '__main__':
    try:
        command, directory, *rest = sys.argv[1:]
        folder = Path(directory).resolve()
        if command == 'record' and len(rest) == 1:
            record(folder, Path(rest[0]))
        elif command == 'verify' and not rest:
            verify(folder)
            print('Release assets verified')
        elif command == 'draft' and not rest:
            draft(folder)
        else:
            raise ValueError('Usage: release-assets.py record DIR APP | verify DIR | draft DIR')
    except (ValueError, KeyError, OSError, subprocess.CalledProcessError, ET.ParseError) as error:
        sys.exit(f'Release failed: {error}')
