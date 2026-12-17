#!/usr/bin/env python3
import importlib.util
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
import xml.etree.ElementTree as ET

spec = importlib.util.spec_from_file_location('release_assets', Path(__file__).with_name('release-assets.py'))
assets = importlib.util.module_from_spec(spec)
spec.loader.exec_module(assets)


class ReleaseAssetsTests(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory()
        self.addCleanup(self.directory.cleanup)
        self.folder = Path(self.directory.name)
        self.metadata = {'repository': 'naijoug/diskhog', 'version': '1.1.0', 'build': '2'}
        (self.folder / 'release-metadata.json').write_text(json.dumps(self.metadata))
        (self.folder / 'DiskHog-1.1.0.zip').write_bytes(b'zip-fixture')
        (self.folder / 'DiskHog-1.1.0.dmg').write_bytes(b'dmg-fixture')
        (self.folder / 'RELEASE_NOTES.md').write_text('Test notes')
        (self.folder / 'appcast.xml').write_text('''<rss xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle"><channel><item>
        <sparkle:version>2</sparkle:version><sparkle:shortVersionString>1.1.0</sparkle:shortVersionString>
        <enclosure url="https://github.com/naijoug/diskhog/releases/download/v1.1.0/DiskHog-1.1.0.zip" length="11" sparkle:edSignature="fixture-signature"/>
        </item></channel></rss>''')
        self.checksums()

    def checksums(self):
        files = sorted(p for p in self.folder.iterdir() if p.name != 'SHA256SUMS')
        (self.folder / 'SHA256SUMS').write_text(''.join(f'{assets.sha256(p)}  {p.name}\n' for p in files))

    def test_valid_candidate(self):
        metadata, names = assets.verify(self.folder)
        self.assertEqual(metadata['build'], '2')
        self.assertEqual(len(names), 6)

    def test_archive_tampering_is_rejected(self):
        (self.folder / 'DiskHog-1.1.0.zip').write_bytes(b'changed')
        with self.assertRaisesRegex(ValueError, 'Checksum mismatch'):
            assets.verify(self.folder)

    def test_feed_version_and_url_cannot_disagree_with_artifact(self):
        path = self.folder / 'appcast.xml'
        original = path.read_text()
        for old, new in [('>2<', '>3<'), ('github.com/naijoug/', 'github.com/other/')]:
            path.write_text(original.replace(old, new))
            self.checksums()
            with self.assertRaises(ValueError):
                assets.verify(self.folder)

    def test_manifest_rejects_traversal_and_missing_assets(self):
        path = self.folder / 'SHA256SUMS'
        original = path.read_text()
        for content in [original.replace('  appcast.xml', '  ../appcast.xml'), '\n'.join(original.splitlines()[1:])]:
            path.write_text(content)
            with self.assertRaises(ValueError):
                assets.verify(self.folder)

    def test_missing_update_signature_is_rejected(self):
        path = self.folder / 'appcast.xml'
        path.write_text(path.read_text().replace('sparkle:edSignature="fixture-signature"', ''))
        self.checksums()
        with self.assertRaisesRegex(ValueError, 'signature'):
            assets.verify(self.folder)

    def test_wrong_github_identity_never_writes(self):
        with patch.object(assets, 'run', return_value='company'), patch.object(assets.subprocess, 'run') as write:
            with self.assertRaisesRegex(ValueError, 'login'):
                assets.draft(self.folder)
            write.assert_not_called()

    def test_published_version_never_overwritten(self):
        responses = ['naijoug', json.dumps({'full_name': 'naijoug/diskhog', 'private': False, 'permissions': {'push': True}}),
                     json.dumps([[{'tag_name': 'v1.1.0', 'draft': False, 'prerelease': False}]])]
        with patch.object(assets, 'run', side_effect=responses), patch.object(assets.subprocess, 'run') as write:
            with self.assertRaisesRegex(ValueError, 'immutable'):
                assets.draft(self.folder)
            write.assert_not_called()

    def test_failed_github_inventory_never_writes(self):
        responses = ['naijoug', json.dumps({'full_name': 'naijoug/diskhog', 'private': False, 'permissions': {'push': True}}),
                     assets.subprocess.CalledProcessError(1, 'gh')]
        with patch.object(assets, 'run', side_effect=responses), patch.object(assets.subprocess, 'run') as write:
            with self.assertRaises(assets.subprocess.CalledProcessError):
                assets.draft(self.folder)
            write.assert_not_called()

    def test_timestamp_build_required_for_1_3_and_later(self):
        def make_candidate(build):
            folder = Path(tempfile.mkdtemp())
            self.addCleanup(lambda: [p.unlink() for p in folder.iterdir()] and folder.rmdir())
            (folder / 'release-metadata.json').write_text(json.dumps({
                'repository': 'naijoug/diskhog',
                'version': '1.3.0',
                'build': build,
            }))
            (folder / 'DiskHog-1.3.0.zip').write_bytes(b'zip-fixture')
            (folder / 'DiskHog-1.3.0.dmg').write_bytes(b'dmg-fixture')
            (folder / 'RELEASE_NOTES.md').write_text('Test notes')
            (folder / 'appcast.xml').write_text(f'''<rss xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle"><channel><item>
            <sparkle:version>{build}</sparkle:version><sparkle:shortVersionString>1.3.0</sparkle:shortVersionString>
            <enclosure url="https://github.com/naijoug/diskhog/releases/download/v1.3.0/DiskHog-1.3.0.zip" length="11" sparkle:edSignature="fixture-signature"/>
            </item></channel></rss>''')
            files = sorted(p for p in folder.iterdir() if p.name != 'SHA256SUMS')
            (folder / 'SHA256SUMS').write_text(''.join(f'{assets.sha256(p)}  {p.name}\n' for p in files))
            return folder

        valid_folder = make_candidate('2612062321')
        metadata, _ = assets.verify(valid_folder)
        self.assertEqual(metadata['build'], '2612062321')

        for invalid_build in ('7', '2613992599', '0612062321'):
            with self.assertRaisesRegex(ValueError, 'Invalid version/build'):
                assets.verify(make_candidate(invalid_build))


if __name__ == '__main__':
    unittest.main()
