"""Exercise CI orchestration and failure propagation without an SDK or device."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]


class CIEntryChecks(unittest.TestCase):
    def exercise(self, test_status=0, *, release=False, navigation_status=0):
        with tempfile.TemporaryDirectory(prefix='eros-ci-entry-') as temporary:
            root = Path(temporary)
            for name in ('scripts/tests', 'ios', 'bin/cache/dart-sdk/bin', '.dart_tool'):
                (root / name).mkdir(parents=True, exist_ok=True)
            (root / 'scripts/tests/test_fixture.py').write_text(
                'import unittest\nclass Fixture(unittest.TestCase):\n'
                '    def test_ready(self): self.assertTrue(True)\n')
            for name in ('scripts/ios_dev.sh', 'scripts/ios_common.sh', 'scripts/ios_lock.py', 'scripts/ios_evidence.py'):
                shutil.copyfile(ROOT / name, root / name)
            for name in ('pubspec.lock', 'Gemfile.lock', 'ios/Podfile.lock'):
                (root / name).write_text('fixed fixture lock\n')
            (root / '.dart_tool/package_config.json').write_text('{}')
            for name, stage in (('scripts/ios_prepare.sh', 'prepare'), ('scripts/ios_env_check.sh', 'check')):
                (root / name).write_text('printf "' + stage + '\\n" >> "$STAGES"\n')
            (root / 'scripts/ios_simulator.py').write_text("print('fixture-UDID')\n")
            flutter = root / 'bin/flutter'
            flutter.write_text('#!/usr/bin/env python3\nimport json,os,pathlib,sys\n'
                              "if sys.argv[1:] == ['--version', '--machine']:\n"
                              "    print(json.dumps({'flutterRoot': str(pathlib.Path(__file__).parents[1])})); sys.exit(0)\n"
                              "if sys.argv[1] == '--version': print('Flutter 3.47.3'); sys.exit(0)\n"
                              "with open(os.environ['STAGES'],'a') as f: f.write(sys.argv[1]+'\\n')\n"
                              "sys.exit(int(os.environ['TEST_STATUS']) if sys.argv[1]=='test' else 0)\n")
            flutter.chmod(0o755)
            dart = root / 'bin/cache/dart-sdk/bin/dart'
            dart.write_text('#!/bin/bash\n'
                            'if [[ "$*" != "--packages=.dart_tool/package_config.json scripts/check_ipad_navigation.dart" ]]; then exit 2; fi\n'
                            'printf "check-navigation\\n" >> "$STAGES"\n'
                            'exit "$NAVIGATION_STATUS"\n')
            dart.chmod(0o755)
            bundle = root / 'bin/bundle'
            bundle.write_text('#!/bin/bash\nshift\nexec "$@"\n')
            bundle.chmod(0o755)
            stages = root / 'stages'
            env = os.environ | {'PATH': str(root / 'bin') + os.pathsep + os.environ['PATH'],
                                'IOS_FLUTTER_BIN': str(flutter), 'STAGES': str(stages),
                                'TEST_STATUS': str(test_status), 'NAVIGATION_STATUS': str(navigation_status),
                                'IOS_LOG_DIR': str(root / 'output')}
            command = ['bash', str(root / 'scripts/ios_dev.sh'), 'ci']
            if release:
                command.append('--release')
            result = subprocess.run(command,
                                    cwd=root, env=env, capture_output=True, text=True, timeout=20)
            self.assertEqual(result.returncode, navigation_status or test_status, result.stdout + result.stderr)
            manifests = [json.loads(p.read_text()) for p in (root / 'output').glob('*.json')]
            navigation = next(m for m in manifests if m['operation'] == 'check-navigation')
            self.assertEqual(navigation['exit_code'], navigation_status)
            self.assertEqual(navigation['status'], 'FAIL' if navigation_status else 'PASS')
            expected_stages = ['prepare', 'check-navigation']
            if navigation_status:
                self.assertEqual(stages.read_text().splitlines(), expected_stages)
                self.assertFalse(any(m['operation'] == 'smoke' for m in manifests))
                return
            expected_stages.append('check')
            if release:
                expected_stages.append('build')
            expected_stages.append('test')
            self.assertEqual(stages.read_text().splitlines(), expected_stages)
            smoke = next(m for m in manifests if m['operation'] == 'smoke')
            self.assertEqual(smoke['exit_code'], test_status)
            self.assertEqual(smoke['status'], 'FAIL' if test_status else 'PASS')
            self.assertIn('Starting flutter test command', (root / 'output' / smoke['log']).read_text())

    def test_ci_builds_only_the_smoke_app(self):
        self.exercise(0)

    def test_release_ci_also_builds_the_production_entry_point(self):
        self.exercise(0, release=True)

    def test_failing_smoke_fails_ci(self):
        self.exercise(42)

    def test_navigation_failure_stops_both_ci_modes_before_any_build(self):
        for release in (False, True):
            with self.subTest(release=release):
                self.exercise(release=release, navigation_status=1)


if __name__ == '__main__':
    unittest.main()
