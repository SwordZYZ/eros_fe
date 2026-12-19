import json
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import android_dev as dev


class AndroidChecks(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.folder = Path(temp.name)
        (self.folder / 'debug').mkdir()
        (self.folder / 'evidence').mkdir()
        self.device = dev.Device('Eros-Test', 5576, self.folder)
        self.device.session.write_text(json.dumps({'boot': 'old'}))

    def test_missing_tool(self):
        with patch.object(dev, 'BIN', self.folder), patch.object(dev, 'SDK', self.folder):
            with self.assertRaisesRegex(RuntimeError, 'Missing tool'):
                dev.doctor()

    def test_checkout_lock(self):
        path = self.folder / 'lock'
        with dev.lock(path), self.assertRaisesRegex(RuntimeError, 'in use'):
            with dev.lock(path):
                self.fail()
        with dev.lock(path):
            pass

    def test_refuse_personal_device_and_invalid_port(self):
        for name, port in [('Pixel_9_Pro', 5576), ('Eros-Test', 5577), ('Eros-../a', 5576)]:
            with self.assertRaises(RuntimeError):
                dev.Device(name, port, self.folder)

    def test_wrong_device_never_killed(self):
        with patch.object(self.device, 'adb', return_value='unrelated\nOK') as adb:
            with self.assertRaisesRegex(RuntimeError, 'Wrong emulator'):
                self.device.stop()
            adb.assert_called_once_with('emu', 'avd', 'name')

    def test_changed_boot_rejected(self):
        with patch.object(self.device, 'identify', return_value={'boot': 'new'}):
            with self.assertRaisesRegex(RuntimeError, 'No matching session'):
                self.device.smoke()

    def test_signing_mismatch_preserves_install(self):
        data = {'certificate': 'new', 'versionCode': 566}
        (self.folder / 'evidence/apk.json').write_text(json.dumps(data))
        with patch.object(self.device, 'verify'), patch.object(
            dev, 'manifest', side_effect=[data, dict(data, certificate='old')]
        ), patch.object(self.device, 'adb', side_effect=[
            'package:' + dev.PKG, 'package:/data/app/base.apk', 'pulled'
        ]) as adb:
            with self.assertRaisesRegex(RuntimeError, 'Signing mismatch'):
                self.device.install()
            self.assertEqual([c.args[0] for c in adb.call_args_list], ['shell', 'shell', 'pull'])

    def test_downgrade_rejected(self):
        data = {'certificate': 'same', 'versionCode': 566}
        dev.compatible(data, 'same', 566)
        with self.assertRaisesRegex(RuntimeError, 'downgrade'):
            dev.compatible(data, 'same', 567)

    def test_toolchain_matches_project(self):
        android = dev.ROOT / 'android'
        spec = dev.SPEC
        settings = (android / 'settings.gradle').read_text()
        plugin = (android / 'app/build.gradle').read_text()
        self.assertIn(spec['agp'], settings)
        self.assertIn(spec['kotlin'], settings)
        self.assertIn(spec['ndk'], plugin)
        self.assertIn('compileSdkVersion ' + str(spec['compileSdk']), plugin)
        self.assertIn('targetSdkVersion ' + str(spec['targetSdk']), plugin)
        self.assertNotIn('com.google.gms.google-services', settings + plugin)
        wrapper = (android / 'gradle/wrapper/gradle-wrapper.properties').read_text()
        self.assertIn('gradle-' + spec['gradle'] + '-bin.zip', wrapper)


class AndroidEvidence(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        root = Path(temp.name)
        self.task = root / 'docs/work/local/repeat'
        self.root = self.task / 'cli'
        self.apk = root / 'build/app/outputs/flutter-apk/app-debug.apk'
        self.apk.parent.mkdir(parents=True)
        (root / '.fvmrc').write_text('{"flutter":"3.47.3"}')
        for replace in (patch.object(dev, 'ROOT', root), patch.object(Path, 'home', return_value=root),
                        patch.dict(dev.os.environ), patch.object(dev, 'run', return_value=''),
                        patch.object(dev, 'check', side_effect=self.fake_check),
                        patch.object(dev, 'manifest', side_effect=self.fake_manifest)):
            replace.start()
            self.addCleanup(replace.stop)

    def fake_check(self, logs):
        (logs / 'tasks.log').write_bytes(self.apk.read_bytes())

    @staticmethod
    def fake_manifest(apk):
        return {'sha256': dev.hashlib.sha256(apk.read_bytes()).hexdigest()}

    def cli(self, action):
        with patch.object(sys, 'argv', ['android_dev.py', action, '--task', 'repeat']), \
                patch('builtins.print') as output:
            dev.main()
        if action == 'report':
            return output.call_args.args[0]

    def build(self, content):
        self.apk.write_bytes(content)
        self.cli('build')
        return self.root / (self.root / 'current').read_text().strip()

    def test_legacy_and_manual_evidence_unchanged(self):
        evidence = self.task / 'evidence'
        evidence.mkdir(parents=True)
        originals = {'REPORT.md': 'manual review', 'apk.json': '{"sha256":"legacy"}',
                     'steps.log': 'old smoke PASS'}
        for name, value in originals.items():
            (evidence / name).write_text(value)
        unbuilt = self.cli('report')
        self.assertIn('No successful build', unbuilt.read_text())
        self.assertNotIn('legacy', unbuilt.read_text())
        self.assertNotIn('smoke PASS', unbuilt.read_text())
        self.build(b'new')
        report = self.cli('report')
        self.assertNotIn('smoke PASS', report.read_text())
        self.assertNotEqual(report, self.cli('report'))
        for name, value in originals.items():
            self.assertEqual((evidence / name).read_text(), value)

    def test_second_build_has_no_smoke_even_if_apk_is_identical(self):
        first = self.build(b'first')
        with patch.object(dev.Device, 'smoke'):
            self.cli('smoke')
        snapshot = self.cli('report')
        old = snapshot.read_text()
        self.assertIn(first.name + ' smoke PASS', old)
        for payload in (b'first', b'second'):
            current = self.build(payload)
            self.assertNotEqual(first, current)
            report = self.cli('report').read_text()
            self.assertIn('Smoke test not run', report)
            self.assertNotIn('smoke PASS', report)
            self.assertNotIn(first.name, report)
            self.assertIn(current.name + ' build PASS', report)
            self.assertIn(self.fake_manifest(self.apk)['sha256'], report)
        self.assertEqual(snapshot.read_text(), old)
        self.assertEqual((first / 'build/app-debug.apk').read_bytes(), b'first')
        self.assertEqual((first / 'logs/tasks.log').read_bytes(), b'first')
        self.assertEqual(json.loads((first / 'evidence/apk.json').read_text())['build_id'], first.name)

    def test_failed_second_attempt_never_reuses_first_apk(self):
        first = self.build(b'first')
        with patch.object(dev.Device, 'smoke'):
            self.cli('smoke')
        snapshot = self.cli('report')
        with patch.object(dev, 'check', side_effect=RuntimeError('preflight failed')):
            with self.assertRaisesRegex(RuntimeError, 'preflight failed'):
                self.cli('build')
        failed = self.cli('report').read_text()
        self.assertIn('build FAIL', failed)
        self.assertIn('No successful build', failed)
        self.assertNotIn('smoke PASS', failed)
        self.assertNotIn(self.fake_manifest(self.apk)['sha256'], failed)
        self.assertIn('smoke PASS', snapshot.read_text())
        self.assertTrue((first / 'evidence/apk.json').exists())
        with patch.object(dev.Device, 'verify'), patch.object(dev.Device, 'adb') as adb:
            for action in ('install', 'smoke'):
                with self.assertRaisesRegex(RuntimeError, 'No successful build'):
                    self.cli(action)
            adb.assert_not_called()
        latest = self.cli('report').read_text()
        self.assertIn('install FAIL', latest)
        self.assertIn('smoke FAIL', latest)
        self.assertNotIn('smoke PASS', latest)

    def test_device_session_outlives_build_attempt(self):
        first = self.build(b'first')
        second = self.build(b'second')
        devices = [dev.Device('Eros-Test', 5576, folder, task=self.task) for folder in (first, second)]
        self.assertEqual(devices[0].session, devices[1].session)
        self.assertEqual(devices[1].session, self.task / 'debug/session.json')
