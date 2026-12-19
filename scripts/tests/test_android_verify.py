import contextlib
import io
import json
from pathlib import Path
import struct
import sys
import tempfile
import threading
import unittest
from unittest.mock import Mock, patch
from types import SimpleNamespace
from urllib.error import HTTPError
from urllib.request import build_opener, ProxyHandler

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import android_verify as verify
import gallery_fixture as fixture


class Verification(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)

    def test_unique_label_with_package_and_bounds(self):
        node = (f'<node package="{verify.dev.PKG}" content-desc="Settings" '
                'enabled="true" bounds="[4,8][24,32]"/>')
        def parse(nodes):
            return list(verify.labels('<?xml version="1.0"?><hierarchy>' + nodes +
                                      '</hierarchy>dumped to /dev/tty'))
        self.assertEqual(verify.target(parse(node), 'Settings'), (14, 20))
        for nodes in [node * 2, node.replace(verify.dev.PKG, 'other'), node.replace('true', 'false')]:
            with self.assertRaises(RuntimeError):
                verify.target(parse(nodes), 'Settings')

    def test_index_preserves_failed_and_successful_observations(self):
        root = self.root / 'evidence'
        root.mkdir()
        (root / 'apk.json').write_text(json.dumps(dict(build_id=self.root.name, sha256='sha')))
        (root / '20261219T090000Z-aaaaaaaaaaaa-tap').mkdir()
        event = root / '20261219T090001Z-bbbbbbbbbbbb-pixel'
        event.mkdir()
        (event / 'event.json').write_text(json.dumps(dict(build=self.root.name, sha256='sha',
                                                         result='captured', rgb=[0, 0, 0])))
        with contextlib.redirect_stdout(io.StringIO()):
            verify.index(self.root)
            verify.index(self.root)
        self.assertEqual(len(list(root.glob('index-*.md'))), 2)
        for path in root.glob('index-*.md'):
            self.assertIn('incomplete', path.read_text())
            self.assertIn('captured', path.read_text())
            self.assertIn('event.json', path.with_suffix('.sha256').read_text())

    def test_ui_short_event_and_unique_long_label(self):
        root = self.root / 'evidence'
        root.mkdir()
        pkg = verify.dev.PKG
        (root / 'apk.json').write_text(json.dumps(dict(build_id=self.root.name, package=pkg, sha256='ab')))
        name = "Reader's " + 'x' * 100
        xml = (f'<?xml version="1.0"?><hierarchy><node package="{pkg}" text="{name}" '
               'enabled="true" bounds="[0,0][4,4]"/></hierarchy>')
        for match in (None, 'reader'):
            device = Mock()
            device.verify.return_value = dict(id='test')
            device.adb.side_effect = ['package:/app.apk', 'ab /app.apk',
                                      'ResumedActivity ' + pkg + '/.MainActivity', xml]
            args = SimpleNamespace(action='ui', match=match, limit=18, png=False)
            with contextlib.redirect_stdout(io.StringIO()) as out:
                verify.observe(device, self.root, args)
            event, label = out.getvalue().splitlines()
            self.assertNotIn('/', event)
            self.assertEqual((root / event / 'ui.xml').read_text(), xml)
            if match:
                self.assertEqual(verify.shlex.split(label), ['2', '2', name])
            else:
                self.assertTrue(label.endswith('…'))

    def test_center_pixel(self):
        frame = struct.pack('<IIII', 2, 2, 1, 0) + bytes(12) + bytes([1, 3, 7, 255])
        self.assertEqual(verify.center(frame), [1, 3, 7])
        with self.assertRaises(RuntimeError):
            verify.center(frame[:-1])

    def test_explicit_reuse_and_failed_attempt(self):
        src = self.root / 'source'
        (src / 'build').mkdir(parents=True)
        (src / 'evidence').mkdir()
        (src / 'build/app-debug.apk').write_bytes(b'test')
        (src / 'evidence/apk.json').write_text(json.dumps(dict(build_id=src.name, sha256='old')))
        with contextlib.redirect_stdout(io.StringIO()), patch.object(
            verify.dev, 'manifest', side_effect=[dict(sha256='old'), dict(sha256='new')]
        ):
            verify.reuse(self.root, src)
            first = verify.dev.attempt(self.root, 'report')
            self.assertEqual(json.loads((first / 'evidence/apk.json').read_text())['reused_from'], src.name)
            with self.assertRaises(RuntimeError):
                verify.reuse(self.root, src)
            current = verify.dev.attempt(self.root, 'report')
            self.assertNotEqual(first, current)
            self.assertFalse((current / 'evidence/apk.json').exists())

    def test_complete_duplicate_stale_wrong_and_damaged(self):
        d = self.root / 'D'
        fixture.seed(d, 'D', 18571)
        audit = lambda: fixture.audit(d, 'D')['errors']
        self.assertEqual(audit(), [])
        with self.assertRaises(FileExistsError):
            fixture.seed(d, 'D', 18571)
        (d / '0001.png').write_bytes(fixture.image(1))
        self.assertTrue(audit())
        (d / '001.png').unlink()
        self.assertIn('page 1 metadata', audit())
        (d / '002.png').write_bytes(fixture.image(3))
        self.assertIn('content 002.png', audit())
        bad = self.root / 'broken'
        fixture.seed(bad, 'D', 18571, True)
        self.assertEqual(len(fixture.audit(bad, 'D')['errors']), 4)

    def test_http_boundaries(self):
        opener = build_opener(ProxyHandler({}))
        with fixture.ThreadingHTTPServer(('127.0.0.1', 0), fixture.Handler) as server:
            port = server.server_port
            opt = server.options = SimpleNamespace(port=port, delay=0.01, split=True, fail=None)
            thread = threading.Thread(target=server.serve_forever, daemon=True)
            thread.start()
            def get(path):
                with opener.open(f'http://127.0.0.1:{port}' + path, timeout=3) as reply:
                    return reply.read()
            try:
                self.assertEqual(get('/img/U/5.png'), fixture.image(5))
                self.assertIn(b'90000085-5', get('/g/U/?p=1'))
                self.assertNotIn(b'90000085-5', get('/g/U/?p=0'))
                self.assertIn(b'/img/U/5.png', get('/s/U/90000085-5'))
                for code in (429, 509):
                    opt.code = code
                    for mode, path in [('first', '/g/U/?p=0'), ('next', '/g/U/?p=1'),
                                       ('image', '/img/U/5.png')]:
                        opt.fail = mode
                        with self.assertRaises(HTTPError) as error:
                            get(path)
                        self.assertEqual(error.exception.code, code)
                        error.exception.close()
            finally:
                server.shutdown()
                thread.join()


if __name__ == '__main__':
    unittest.main()
