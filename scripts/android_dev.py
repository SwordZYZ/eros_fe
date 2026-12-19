"""Local Android builds and dedicated emulator sessions. Python 3.9+, POSIX."""
import argparse
import contextlib
import fcntl
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import time
import uuid

ROOT = Path(__file__).resolve().parents[1]
SPEC = json.loads((ROOT / 'scripts/android_toolchain.json').read_text())
SDK = Path(os.environ.get('ANDROID_HOME', '/missing-sdk'))
TOOLS = SDK / 'build-tools' / SPEC['buildTools']
EMU = SDK / 'emulator/emulator'
ADB = SDK / 'platform-tools/adb'
BIN = ROOT / '.fvm/flutter_sdk/bin'
PKG = SPEC['package']
DEVICE_ACTIONS = ('start', 'install', 'smoke', 'reboot', 'stop')
DEBUG_KEYS = ('ANDROID_DEBUG_STORE', 'ANDROID_DEBUG_ALIAS',
              'ANDROID_DEBUG_STORE_PASSWORD', 'ANDROID_DEBUG_PASSWORD')


def require(ok, message):
    if not ok:
        raise RuntimeError(message)


@contextlib.contextmanager
def lock(path):
    with path.open('a') as f:
        try:
            fcntl.flock(f, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            raise RuntimeError('Checkout or emulator in use')
        yield


def run(*args, cwd=ROOT, timeout=120, log=None, check=True):
    # Never echo the environment, signing material or raw device output.
    with tempfile.TemporaryFile() if log is None else log.open('wb') as out:
        result = subprocess.run(args, cwd=cwd, stdout=out, stderr=subprocess.STDOUT,
                                timeout=timeout)
        if check:
            require(not result.returncode, f'{Path(args[0]).name} failed ({result.returncode})'
                    + (f', see {log}' if log else ''))
        if log is None:
            out.seek(0)
            return out.read().decode(errors='replace').strip()


def doctor():
    require(SDK.is_absolute() and SDK.is_dir(), 'Set ANDROID_HOME to an absolute SDK directory')
    java = Path(os.environ.get('JAVA_HOME', '/missing-jdk')) / 'bin/java'
    for tool in (java, BIN / 'dart', BIN / 'flutter', ADB, EMU, TOOLS / 'aapt', TOOLS / 'apksigner'):
        require(tool.is_file() and os.access(tool, os.X_OK), f'Missing tool: {tool}')
    require(f'version "{SPEC["java"]}.' in run(java, '-version'), 'Expected JDK 17')
    version = json.loads((ROOT / '.fvmrc').read_text())['flutter']
    require(f'Flutter {version} ' in run(BIN / 'flutter', '--version'), f'Expected Flutter {version}')
    selected = run(BIN / 'flutter', 'doctor', '-v', check=False, timeout=240)
    selected_java = re.search(r'Java binary at: (.+)', selected)
    require(selected_java and Path(selected_java[1].strip()).resolve() == java.resolve(),
            'Flutter selected another JDK or could not locate Java. Check flutter doctor -v.')
    require((SDK / f'platforms/android-{SPEC["compileSdk"]}/android.jar').is_file(), 'Missing SDK platform')
    for ndk in [SPEC['ndk'], *SPEC['pluginNdks']]:
        require((SDK / 'ndk' / ndk / 'source.properties').is_file(), f'Missing ndk;{ndk}')
    require(re.search(r'accel:\s+0\b', run(EMU, '-accel-check')), 'Hardware acceleration unavailable')
    if any(os.getenv(k) for k in DEBUG_KEYS):
        require(all(os.getenv(k) for k in DEBUG_KEYS), 'Incomplete Android Debug signing environment')
        path = Path(os.environ[DEBUG_KEYS[0]])
        require(path.is_absolute() and path.is_file() and ROOT not in path.resolve().parents,
                'Use an existing absolute Debug keystore outside the checkout')
    free = shutil.disk_usage(ROOT).free // 2**30
    require(free >= 4, 'Less than 4 GiB free on checkout volume')
    print(f'Flutter {version}, JDK {SPEC["java"]}, {free} GiB free, '
          + ('dedicated Debug key' if os.getenv(DEBUG_KEYS[0]) else 'SDK Debug key'))


def prepare(logs):
    doctor()
    for name, cmd in (
        ('pub', ['flutter', 'pub', 'get', '--enforce-lockfile']),
        ('generate', ['dart', 'run', 'build_runner', 'build', '--delete-conflicting-outputs', '--fail-on-severe']),
        ('intl', ['dart', 'run', 'intl_utils:generate']),
        ('wrapper', ['flutter', 'build', 'apk', '--debug', '--no-pub', '--config-only']),
    ):
        run(BIN / cmd[0], *cmd[1:], log=logs / (name + '.log'), timeout=1800)
    props = (ROOT / 'android/local.properties').read_text().splitlines()
    for key, path in [('sdk.dir', SDK), ('flutter.sdk', BIN.parent)]:
        require(any(line.startswith(key + '=') and Path(line.split('=', 1)[1]).resolve() == path.resolve()
                    for line in props), f'Flutter selected a different {key}')


def check(logs):
    prepare(logs)
    graph = logs / 'tasks.log'
    run('./gradlew', ':app:assembleDebug', ':app:assembleRelease', '--dry-run', '--console=plain',
        cwd=ROOT / 'android', timeout=1800, log=graph)
    require(not re.search(r'(?i):\S*(GoogleServices|Crashlytics)', graph.read_text()),
            'Unexpected Firebase tasks')


def fingerprint(apk):
    output = run(TOOLS / 'apksigner', 'verify', '--print-certs', apk)
    matches = re.findall(r'^Signer #\d+ certificate SHA-256 digest: ([a-fA-F0-9]{64})$', output, re.M)
    require(len(matches) == 1, 'Expected one APK signer')
    return matches[0].lower()


def manifest(apk):
    info = run(TOOLS / 'aapt', 'dump', 'badging', apk)
    match = re.search(r"package: name='([^']+)' versionCode='(\d+)' versionName='([^']*)'", info)
    require(match and match[1] == PKG, 'Wrong APK package')
    with apk.open('rb') as f:
        digest = hashlib.sha256()
        for data in iter(lambda: f.read(1024 * 1024), b''):
            digest.update(data)
    return dict(package=PKG, versionCode=int(match[2]), versionName=match[3],
                certificate=fingerprint(apk), sha256=digest.hexdigest())


def new_id():
    return time.strftime('%Y%m%dT%H%M%SZ', time.gmtime()) + '-' + uuid.uuid4().hex[:12]


def attempt(task, action):
    """Select the latest attempt under the checkout lock, even if it failed."""
    root = task / 'cli'
    current = root / 'current'
    if action == 'build':
        folder = root / new_id()
        folder.mkdir(parents=True)
        # Advance before preflight so failures cannot fall back to the previous APK.
        pending = root / 'current.tmp'
        pending.write_text(folder.name + '\n')
        pending.replace(current)
    elif current.exists():
        build_id = current.read_text().strip()
        require(re.fullmatch(r'\d{8}T\d{6}Z-[0-9a-f]{12}', build_id), 'Invalid build ID')
        folder = root / build_id
        require(folder.is_dir(), 'Missing build directory')
    else:
        # Legacy logs have no reliable association with a particular APK.
        folder = root / 'unbuilt'
    for child in ('logs', 'build', 'evidence'):
        (folder / child).mkdir(parents=True, exist_ok=True)
    return folder


def write_report(folder):
    evidence = folder / 'evidence'
    apk = evidence / 'apk.json'
    history = evidence / 'steps.log'
    steps = history.read_text() if history.exists() else ''
    report = evidence / ('report-' + new_id() + '.md')
    with report.open('x') as stream:
        stream.write(f'# Android development\n\nBuild ID `{folder.name}`\n\n')
        if apk.exists():
            stream.write('```json\n' + apk.read_text() + '```\n\n')
        else:
            stream.write('No successful build recorded.\n\n')
        if not any(' smoke ' in line for line in steps.splitlines()):
            stream.write('Smoke test not run.\n\n')
        stream.write('```\n' + steps + '```\n')
    return report


def build(folder):
    logs = folder / 'logs'
    check(logs)
    run(BIN / 'flutter', 'build', 'apk', '--debug', '--no-pub', log=logs / 'build.log', timeout=3600)
    apk = ROOT / 'build/app/outputs/flutter-apk/app-debug.apk'
    data = manifest(apk)
    data['build_id'] = folder.name
    data['flutter'] = json.loads((ROOT / '.fvmrc').read_text())['flutter']
    data['toolchain'] = SPEC
    data['commit'] = run('git', 'rev-parse', 'HEAD')
    data['dirty'] = bool(run('git', 'status', '--porcelain'))
    shutil.copyfile(apk, folder / 'build/app-debug.apk')
    pending = folder / 'evidence/apk.json.tmp'
    pending.write_text(json.dumps(data, indent=2) + '\n')
    pending.replace(folder / 'evidence/apk.json')


def compatible(new, old_cert, old_code):
    require(new['certificate'] == old_cert, 'Signing mismatch. Existing data preserved.')
    require(new['versionCode'] >= old_code, 'Refusing downgrade')


class Device:
    def __init__(self, avd, port, folder, *, task=None):
        require(re.fullmatch(r'Eros[-_][A-Za-z0-9_-]+', avd), 'Use a dedicated Eros- or Eros_ AVD')
        require(5554 <= port <= 5682 and port % 2 == 0, 'Invalid emulator console port')
        self.avd = avd
        self.port = port
        self.serial = f'emulator-{port}'
        self.folder = folder
        self.session_id = None
        self.session = (task or folder) / 'debug/session.json'

    def adb(self, *args, **kwargs):
        return run(ADB, '-s', self.serial, *args, **kwargs)

    def identify(self):
        name = self.adb('emu', 'avd', 'name').splitlines()
        require(name and name[0] == self.avd, 'Wrong emulator name')
        require(self.adb('shell', 'getprop', 'ro.build.version.sdk') == str(SPEC['emulatorApi']),
                'Wrong API level')
        boot = self.adb('shell', 'cat', '/proc/sys/kernel/random/boot_id')
        require(re.fullmatch(r'[0-9a-f-]{36}', boot), 'No emulator boot ID')
        return dict(avd=self.avd, serial=self.serial, boot=boot)

    def save_session(self, data):
        tmp = self.session.with_suffix('.tmp')
        tmp.write_text(json.dumps(data))
        tmp.replace(self.session)

    def read_session(self):
        require(self.session.is_file(), 'No matching session. Refusing to touch device.')
        data = json.loads(self.session.read_text())
        if 'id' in data:
            require(re.fullmatch(r'\d{8}T\d{6}Z-[0-9a-f]{12}', data['id']), 'Invalid session ID')
            self.session_id = data['id']
        return data

    def verify(self):
        data = self.read_session()
        require('pending' not in data, 'Reboot pending. Retry reboot to verify identity.')
        require({k: v for k, v in data.items() if k != 'id'} == self.identify(),
                'No matching session. Refusing to touch device.')
        return data

    def fingerprint(self):
        path = self.adb('emu', 'avd', 'path').splitlines()
        require(path and Path(path[0]).is_absolute(), 'Missing AVD path')
        android_id = self.adb('shell', 'settings', 'get', 'secure', 'android_id')
        require(re.fullmatch(r'[0-9a-f]{1,16}', android_id), 'Missing Android ID')
        return hashlib.sha256((path[0] + '\n' + android_id).encode()).hexdigest()

    def reboot(self):
        data = self.read_session()
        require(data.get('avd') == self.avd and data.get('serial') == self.serial,
                'No matching session. Refusing to touch device.')
        if 'pending' not in data:
            self.verify()
            fingerprint = self.fingerprint()
            self.verify()
            self.adb('reboot')
            # Only an acknowledged reboot permits a boot ID transition.
            data['pending'] = fingerprint
            self.save_session(data)

        for _ in range(120):
            time.sleep(2)
            try:
                ready = self.adb('shell', 'getprop', 'sys.boot_completed', check=False, timeout=10)
            except subprocess.TimeoutExpired:
                continue
            if ready != '1':
                continue
            current = self.identify()
            if current['boot'] == data['boot']:
                continue
            require(self.fingerprint() == data['pending'] and self.identify() == current,
                    'Device changed during reboot. Refusing to resume.')
            del data['pending']
            data.update(current)
            self.save_session(data)
            return
        raise RuntimeError('Reboot timed out. Retry reboot to verify identity.')

    def start(self):
        require(not self.session.exists(), 'Session exists. Stop it before restarting.')
        require(re.search(rf'^{self.serial}\s', run(ADB, 'devices'), re.M) is None, 'Port occupied')
        require(self.avd in run(EMU, '-list-avds').splitlines(), 'Dedicated AVD not found')
        env = {k: v for k, v in os.environ.items() if k not in DEBUG_KEYS and
               k.lower() not in ('http_proxy', 'https_proxy', 'all_proxy')}
        self.session_id = new_id()
        path = self.folder / 'logs' / f'emulator-{self.session_id}.log'
        with path.open('xb') as log:
            proc = subprocess.Popen([EMU, '-avd', self.avd, '-port', str(self.port), '-no-snapshot',
                                     '-no-window', '-no-audio', '-no-boot-anim', '-gpu', 'swiftshader'],
                                    stdin=subprocess.DEVNULL, stdout=log, stderr=subprocess.STDOUT,
                                    start_new_session=True, env=env)
        try:
            for _ in range(120):
                require(proc.poll() is None, f'Emulator exited. Check {path}')
                if self.adb('shell', 'getprop', 'sys.boot_completed', check=False, timeout=10) == '1':
                    self.save_session(dict(self.identify(), id=self.session_id))
                    return
                time.sleep(2)
            raise RuntimeError('Emulator boot timed out')
        except BaseException:
            if proc.poll() is None:
                proc.terminate()
            raise

    def stop(self):
        self.verify()
        self.adb('emu', 'kill')
        for _ in range(30):
            if not re.search(rf'^{self.serial}\s', run(ADB, 'devices'), re.M):
                self.session.unlink()
                return
            time.sleep(1)
        raise RuntimeError('Emulator still connected')

    def install(self):
        self.verify()
        require((self.folder / 'evidence/apk.json').is_file(), 'No successful build recorded')
        apk = self.folder / 'build/app-debug.apk'
        data = manifest(apk)
        saved = json.loads((self.folder / 'evidence/apk.json').read_text())
        require(all(saved[k] == v for k, v in data.items()), 'APK differs from build record')
        listing = self.adb('shell', 'pm', 'list', 'packages', PKG).splitlines()
        if 'package:' + PKG in listing:
            paths = self.adb('shell', 'pm', 'path', PKG).splitlines()
            base = next((x[8:] for x in paths if x.startswith('package:') and x.endswith('/base.apk')), None)
            require(base, 'Cannot verify installed APK')
            with tempfile.TemporaryDirectory() as tmp:
                old = Path(tmp) / 'base.apk'
                self.adb('pull', base, old)
                previous = manifest(old)
                compatible(data, previous['certificate'], previous['versionCode'])
        self.verify()
        result = self.adb('install', '-r', apk, timeout=300)
        require('Success' in result, 'Install failed')

    def smoke(self):
        self.verify()
        apk = self.folder / 'evidence/apk.json'
        require(apk.exists(), 'No successful build recorded')
        record = json.loads(apk.read_text())
        paths = self.adb('shell', 'pm', 'path', PKG).splitlines()
        require(len(paths) == 1 and paths[0].startswith('package:/'), 'Missing or split install')
        installed = self.adb('shell', 'sha256sum', paths[0][8:])
        require(installed.startswith(record['sha256'] + ' '), 'Installed APK differs from build record')
        self.adb('shell', 'am', 'force-stop', PKG)
        start = self.adb('shell', 'am', 'start', '-W', '-n', PKG + '/.MainActivity')
        require('Status: ok' in start, 'Launch failed')
        pid = self.adb('shell', 'pidof', PKG)
        time.sleep(8)
        require(pid and pid == self.adb('shell', 'pidof', PKG), 'Process restarted')
        state = self.adb('shell', 'dumpsys', 'activity', 'activities')
        require(any('ResumedActivity' in line and PKG + '/' in line for line in state.splitlines()),
                'Main activity not foreground')
        errors = self.adb('logcat', '-b', 'crash', '--pid=' + pid, '-d')
        require('FATAL EXCEPTION' not in errors and 'Fatal signal' not in errors, 'Crash detected')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('action', choices=['doctor', 'prepare', 'check', 'build', *DEVICE_ACTIONS, 'report'])
    parser.add_argument('--task', default='android-dev')
    parser.add_argument('--avd', default='Eros-API35')
    parser.add_argument('--port', type=int, default=5576)
    args = parser.parse_args()
    require(re.fullmatch(r'[a-zA-Z0-9_-]+', args.task), 'Invalid task name')
    parent = ROOT / 'docs/work/local'
    task = parent / args.task
    (task / 'debug').mkdir(parents=True, exist_ok=True)
    for key in ['KEYSTORE', 'KEYSTORE_PASSWORD', 'KEY_ALIAS', 'KEY_PASSWORD']:
        os.environ.pop(key, None)
    with contextlib.ExitStack() as stack:
        stack.enter_context(lock(parent / '.android-dev.lock'))
        folder = attempt(task, args.action)
        if args.action == 'report':
            print(write_report(folder))
            return
        if args.action == 'build':
            print('Build ID', folder.name, flush=True)
        if args.action in ('prepare', 'check'):
            logs = folder / 'logs' / (args.action + '-' + new_id())
            logs.mkdir()
        if args.action in DEVICE_ACTIONS:
            shared = Path.home() / '.android/eros-locks'
            shared.mkdir(parents=True, exist_ok=True)
            device = Device(args.avd, args.port, folder, task=task)
            for key in [args.avd, device.serial]:
                stack.enter_context(lock(shared / key))
        history = folder / 'evidence/steps.log'
        result = 'FAIL'
        try:
            if args.action == 'doctor':
                doctor()
            elif args.action == 'prepare':
                prepare(logs)
            elif args.action == 'check':
                check(logs)
            elif args.action == 'build':
                build(folder)
            else:
                getattr(device, args.action)()
            result = 'PASS'
        finally:
            with history.open('a') as stream:
                stamp = time.strftime('%Y-%m-%dT%H:%M:%SZ', time.gmtime())
                target = ''
                if args.action in DEVICE_ACTIONS:
                    target = f' {device.serial} API-{SPEC["emulatorApi"]}'
                    if device.session_id:
                        target += f' session={device.session_id}'
                stream.write(f'{stamp} {folder.name} {args.action} {result}{target}\n')
        print(args.action, result)


if __name__ == '__main__':
    try:
        main()
    except (RuntimeError, OSError, subprocess.TimeoutExpired, ValueError) as error:
        sys.exit(str(error))
