#!/usr/bin/env python3
"""Short, session-bound Android observations for Eros. Run with --help."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shlex
import shutil
import struct
import subprocess
import sys
import xml.etree.ElementTree as ET

sys.dont_write_bytecode = True
import android_dev as dev
from android_dev import require


def reuse(task, source):
    """Explicit import creates a new attempt, never falls back after failure."""
    folder = dev.attempt(task, 'build')
    print('Attempt', folder.name, flush=True)
    record = json.loads((source / 'evidence/apk.json').read_text())
    require(record['build_id'] == source.name, 'Source build ID mismatch')
    apk = folder / 'build/app-debug.apk'
    shutil.copyfile(source / 'build/app-debug.apk', apk)
    require(all(record[k] == v for k, v in dev.manifest(apk).items()), 'APK differs from record')
    record.setdefault('original_build_id', source.name)
    record.update(build_id=folder.name, reused_from=source.name)
    tmp = folder / 'evidence/apk.json.tmp'
    tmp.write_text(json.dumps(record, indent=2) + '\n')
    tmp.replace(folder / 'evidence/apk.json')
    print('Reused', source.name, record['sha256'])


def labels(xml):
    root = ET.fromstring(xml[xml.index('<?xml'):xml.index('</hierarchy>') + len('</hierarchy>')])
    for node in root.iter('node'):
        name = ' '.join((node.get('content-desc') or node.get('text') or '').split())
        bounds = re.fullmatch(r'\[(\d+),(\d+)\]\[(\d+),(\d+)\]', node.get('bounds', ''))
        if name and bounds and node.get('package') == dev.PKG and node.get('enabled') == 'true':
            x, y, right, bottom = map(int, bounds.groups())
            if x < right and y < bottom:
                yield name, (x + right) // 2, (y + bottom) // 2


def target(nodes, name):
    hits = [(x, y) for label, x, y in nodes if label == name]
    require(len(hits) == 1, f'{len(hits)} exact matches. Inspect ui before tapping.')
    return hits[0]


def center(data):
    width, height, fmt = struct.unpack_from('<III', data)
    offset = len(data) - width * height * 4
    require(width and height and fmt in (1, 2) and offset in (12, 16), 'Unknown screencap layout')
    i = offset + 4 * (width * (height // 2) + width // 2)
    return list(data[i:i+3])


def foreground(device):
    activity = device.adb('shell', 'dumpsys', 'activity', 'activities')
    require(any('ResumedActivity' in line and dev.PKG + '/' in line
                for line in activity.splitlines()), 'Eros is not foreground')


def index(folder):
    """Snapshot immutable observations only. A captured action is not a verdict."""
    root = folder / 'evidence'
    record = json.loads((root / 'apk.json').read_text())
    require(record['build_id'] == folder.name, 'Wrong build')
    lines = [f'# {folder.name}', '', f'APK `{record["sha256"]}`', '']
    files = [root / 'apk.json']
    incomplete = count = 0
    for path in sorted(root.iterdir()):
        if not re.fullmatch(r'\d{8}T\d{6}Z-[a-f0-9]{12}-(tap|ui|pixel)', path.name):
            continue
        count += 1
        event = path / 'event.json'
        data = json.loads(event.read_text()) if event.is_file() else {}
        status = data.get('result', 'incomplete')
        if (data.get('build') != folder.name or data.get('sha256') != record['sha256']
                or (path.name.endswith(('-ui', '-tap')) and not (path / 'ui.xml').is_file())):
            status = 'incomplete'
        incomplete += status == 'incomplete'
        session = data.get('session', {}).get('id', '?')
        parts = [f'- `{path.name}` {status} session=`{session}`']
        for name in ('event.json', 'ui.xml', 'screen.png'):
            if (path / name).is_file():
                files.append(path / name)
                parts.append(f'[{name}]({path.name}/{name})')
        lines.append(' '.join(parts))
    dest = root / ('index-' + dev.new_id() + '.md')
    with dest.open('x') as stream:
        stream.write('\n'.join(lines) + '\n')
    with dest.with_suffix('.sha256').open('x') as stream:
        for path in files + [dest]:
            stream.write(f'{hashlib.sha256(path.read_bytes()).hexdigest()}  {path.relative_to(root)}\n')
    print(dest, f'events={count} incomplete={incomplete}')


def observe(device, folder, args):
    session = device.verify()
    record = json.loads((folder / 'evidence/apk.json').read_text())
    require(record['build_id'] == folder.name and record['package'] == dev.PKG, 'Wrong build')
    paths = device.adb('shell', 'pm', 'path', dev.PKG).splitlines()
    require(len(paths) == 1 and paths[0].startswith('package:/'), 'Missing or split install')
    sha = device.adb('shell', 'sha256sum', paths[0][8:]).split()[0]
    require(sha == record['sha256'], 'Installed APK differs from record')
    foreground(device)
    if args.action == 'status':
        print(device.serial, device.avd, 'API', dev.SPEC['emulatorApi'], folder.name,
              record['versionName'], sha[:12], 'foreground')
        return

    dest = folder / 'evidence' / (dev.new_id() + '-' + args.action)
    dest.mkdir()
    print(dest.name, flush=True)
    meta = dict(build=folder.name, sha256=sha, session=session, action=args.action,
                label=getattr(args, 'label', None), result='incomplete')
    event = dest / 'event.json'
    event.write_text(json.dumps(meta))
    if args.action == 'pixel':
        meta['rgb'] = center(capture(device))
        print(meta['rgb'])
    else:
        xml = device.adb('exec-out', 'uiautomator', 'dump', '/dev/tty')
        (dest / 'ui.xml').write_text(xml)
        nodes = list(labels(xml))
        require(nodes, 'No Eros labels. Inspect foreground, overlay or loading state.')
        if args.action == 'ui':
            if args.match:
                nodes = [n for n in nodes if args.match.casefold() in n[0].casefold()]
            for name, x, y in nodes[:args.limit]:
                if len(name) <= 90:
                    print(x, y, name)
                elif args.match and len(nodes) == 1:
                    print(x, y, shlex.quote(name))
                else:
                    print(x, y, name[:89] + '…')
            if len(nodes) > args.limit:
                print(len(nodes) - args.limit, 'more in ui.xml')
            if args.png:
                image = capture(device, '-p')
                require(image.startswith(b'\x89PNG'), 'Screenshot failed')
                (dest / 'screen.png').write_bytes(image)
        else:
            x, y = target(nodes, args.label)
            device.verify()
            foreground(device)
            device.adb('shell', 'input', 'tap', str(x), str(y))
            meta['tap'] = [x, y]
            print('Tap sent. Check resulting UI.')
    meta['result'] = 'captured' if args.action != 'tap' else 'sent'
    event.write_text(json.dumps(meta, indent=2) + '\n')


def capture(device, *args):
    return subprocess.check_output([dev.ADB, '-s', device.serial, 'exec-out', 'screencap', *args],
                                   timeout=20)


def main():
    os.umask(0o077)
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--task', required=True)
    sub = parser.add_subparsers(dest='action', required=True)
    sub.add_parser('reuse', help='import a trusted CLI build directory').add_argument('source', type=Path)
    sub.add_parser('index', help='snapshot events and checksums without a device')
    sub.add_parser('status', help='verify session, installed SHA and foreground')
    sub.add_parser('pixel', help='sample center RGB')
    sub.add_parser('tap', help='send a tap to one exact Eros label').add_argument('label')
    ui = sub.add_parser('ui', help='record hierarchy and list a short selection')
    ui.add_argument('--match', help='only print labels containing this text')
    ui.add_argument('--png', action='store_true')
    ui.add_argument('--limit', type=int, default=18)
    args = parser.parse_args()
    require(re.fullmatch(r'[a-zA-Z0-9_-]+', args.task), 'Invalid task')
    parent = dev.ROOT / 'docs/work/local'
    task = parent / args.task
    require((task / 'debug').is_dir(), 'Initialize task with android_dev.sh first')
    with dev.lock(parent / '.android-dev.lock'):
        if args.action == 'reuse':
            return reuse(task, args.source.resolve())
        build_id = (task / 'cli/current').read_text().strip()
        require(re.fullmatch(r'\d{8}T\d{6}Z-[0-9a-f]{12}', build_id), 'Invalid build ID')
        folder = task / 'cli' / build_id
        if args.action == 'index':
            return index(folder)
        session = json.loads((task / 'debug/session.json').read_text())
        port = int(session['serial'].removeprefix('emulator-'))
        device = dev.Device(session['avd'], port, folder, task=task)
        locks = Path.home() / '.android/eros-locks'
        with dev.lock(locks / device.avd), dev.lock(locks / device.serial):
            observe(device, folder, args)


if __name__ == '__main__':
    try:
        main()
    except (RuntimeError, OSError, ValueError, KeyError, ET.ParseError, struct.error,
            subprocess.SubprocessError) as error:
        sys.exit(str(error))
