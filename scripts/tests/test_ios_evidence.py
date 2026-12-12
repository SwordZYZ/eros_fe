"""Evidence collection must return the command status even with orphaned pipes."""
import hashlib
import json
import os
from pathlib import Path
import shutil
import signal
import subprocess
import sys
import tempfile
import unittest

SOURCE = Path(__file__).resolve().parents[1] / 'ios_evidence.py'


class EvidenceChecks(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix='eros-evidence-')
        self.root = Path(self.temporary.name)
        (self.root / 'scripts').mkdir()
        self.capture = self.root / 'scripts/ios_evidence.py'
        shutil.copyfile(SOURCE, self.capture)

    def tearDown(self):
        pidfile = self.root / 'orphan.pid'
        if pidfile.exists():
            try:
                os.kill(int(pidfile.read_text()), signal.SIGKILL)
            except ProcessLookupError:
                pass
        self.temporary.cleanup()

    def invoke(self, command):
        result = subprocess.run([sys.executable, str(self.capture), '--label', 'check',
                                 '--output', str(self.root / 'output'), '--'] + command,
                                capture_output=True, text=True, timeout=8)
        manifest = json.loads(next((self.root / 'output').glob('*.json')).read_text())
        return result, manifest

    def test_local_tools_are_optional(self):
        result, manifest = self.invoke([sys.executable, '-c', 'pass'])
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertFalse((self.root / 'local_tools').exists())
        sources = manifest['source_sha256']
        self.assertIn('scripts/ios_evidence.py', sources)
        self.assertFalse(any(path.startswith('local_tools/') for path in sources))

    def test_local_tool_sources_are_hashed_recursively(self):
        files = {
            'local_tools/probe.dart': b'void main() {}\n',
            'local_tools/fixtures/data.dart': b'const sample = 1;\n',
            'local_tools/helper.py': b'print(1)\n',
            'local_tools/run.sh': b'echo ok\n',
        }
        for name, data in files.items():
            path = self.root / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(data)
        (self.root / 'local_tools/output.log').write_text('not source')
        result, manifest = self.invoke([sys.executable, '-c', 'pass'])
        self.assertEqual(result.returncode, 0, result.stderr)
        sources = manifest['source_sha256']
        for name, data in files.items():
            self.assertEqual(sources[name], hashlib.sha256(data).hexdigest())
        self.assertNotIn('local_tools/output.log', sources)

    def test_failure_is_recorded_and_propagated(self):
        result, manifest = self.invoke([sys.executable, '-c',
                                        "import sys; print('assertion failed'); sys.exit(42)"])
        self.assertEqual(result.returncode, 42)
        self.assertEqual(manifest['exit_code'], 42)
        self.assertEqual(manifest['status'], 'FAIL')
        self.assertIn('assertion failed', result.stdout)

    def test_missing_command_is_recorded(self):
        result, manifest = self.invoke(['/no-such-eros-command'])
        self.assertEqual(result.returncode, 127)
        self.assertEqual(manifest['status'], 'FAIL')

    def test_escaped_console_pipe_does_not_hold_capture_open(self):
        payload = ("import subprocess; from pathlib import Path; "
                   "p=subprocess.Popen(['/bin/sleep','60'],start_new_session=True); "
                   f"Path({str(self.root / 'orphan.pid')!r}).write_text(str(p.pid)); "
                   "print('main command returned',flush=True)")
        result, manifest = self.invoke([sys.executable, '-c', payload])
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(manifest['status'], 'PASS')
        os.kill(int((self.root / 'orphan.pid').read_text()), 0)


if __name__ == '__main__':
    unittest.main()
