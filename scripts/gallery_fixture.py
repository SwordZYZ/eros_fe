#!/usr/bin/env python3
"""Generate Eros .info galleries, serve local images, or audit a pulled copy."""
import argparse
import hashlib
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
from pathlib import Path
import random
import re
import struct
import time
from urllib.parse import urlsplit
import zlib

# Total pages, already complete. P preserves the large-image workload.
CASES = {'A': (8, 1), 'B': (10, 1), 'C': (6, 1), 'D': (4, 4), 'U': (8, 3),
         'L': (200, 200), 'P': (200, 200)}


def rgb(page):
    return [50 + page % 180, (page * 71) % 240, 171]


def image(page, large=False):
    def chunk(tag, data):
        return struct.pack('>I', len(data)) + tag + data + struct.pack('>I', zlib.crc32(tag + data))

    w, h = (1200, 1800) if large else (320, 480)
    row = b'\0' + bytes(rgb(page)) * w
    raw = row * h
    if large:
        rng = random.Random(34)
        raw = b''.join(b'\0' + rng.randbytes(w * 3) for _ in range(320)) + row * (h - 320)
    header = struct.pack('>IIBBBBB', w, h, 8, 2, 0, 0, 0)
    return (b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', header)
            + chunk(b'IDAT', zlib.compress(raw, 1 if large else 6)) + chunk(b'IEND', b''))


def seed(folder, key, port, fault=None):
    if fault and key != 'D':
        raise ValueError('Fault injection only generates a fresh D copy')
    folder.mkdir(parents=True)
    total, count = CASES[key]
    gid = 90000000 + ord(key)
    url = f'http://127.0.0.1:{port}'
    items = []
    for i in range(1, total + 1):
        name = f'{i:04}.png' if key == 'P' else f'{i:03}.png'
        if i <= count:
            (folder / name).write_bytes(image(i, key == 'P'))
        items.append(dict(gid=gid, token='local00001', ser=i, filePath=name,
                          status=3 if i <= count else 1, imageUrl=f'{url}/img/{key}/{i}.png',
                          href=f'{url}/s/{key}/{gid}-{i}'))
    meta = dict(gid=gid, token='local00001', title=key, dirPath='', fileCount=total,
                completCount=count, status=3 if total == count else 6,
                coverImage=items[0]['filePath'], addTime=1797500000000 + gid, url=f'{url}/g/{key}/')
    (folder / '.info').write_text(json.dumps(meta) + '\n' + json.dumps(items))
    if fault:
        (folder / '002.png').unlink()
        (folder / '003.png').write_bytes(b'')
        (folder / '004.png').write_bytes(b'not an image')


def audit(folder, key):
    """Validate a completed gallery. Do not collapse 001.png and 0001.png."""
    total = CASES[key][0]
    meta, items = map(json.loads, (folder / '.info').read_text().splitlines()[:2])
    errors = []
    if (meta.get('gid'), meta.get('fileCount'), meta.get('completCount'), meta.get('status')) != (
            90000000 + ord(key), total, total, 3):
        errors.append('metadata')
    by_page = {}
    for item in items:
        by_page.setdefault(item.get('ser'), []).append(item)
    files = {}
    hashes = {}
    for path in sorted(folder.iterdir()):
        if path.name == '.info':
            continue
        m = re.fullmatch(r'(\d+)\.png', path.name)
        if not m or not path.is_file() or not 1 <= int(m[1]) <= total:
            errors.append('extra ' + path.name)
            continue
        i = int(m[1])
        files.setdefault(i, []).append(path.name)
        hashes[path.name] = hashlib.sha256(path.read_bytes()).hexdigest()
        if hashes[path.name] != hashlib.sha256(image(i, key == 'P')).hexdigest():
            errors.append('content ' + path.name)
    if len(items) != total:
        errors.append('item count')
    for i in range(1, total + 1):
        names = files.get(i, [])
        rows = by_page.get(i, [])
        if len(names) != 1:
            errors.append(f'page {i} files {names}')
        if (len(rows) != 1 or rows[0].get('status') != 3 or
                str(rows[0].get('filePath')).split('/')[-1] not in names):
            errors.append(f'page {i} metadata')
    return dict(case=key, errors=errors, sha256=hashes)


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        uri = urlsplit(self.path)
        match = re.fullmatch(r'/(g|s|img)/([ABCDULP])/(.*)', uri.path)
        if not match:
            return self.send_error(404)
        kind, key, tail = match.groups()
        opt = self.server.options
        base = f'http://127.0.0.1:{opt.port}'
        total = CASES[key][0]
        gid = 90000000 + ord(key)
        fail = {'first': ('g', 'p=0'), 'next': ('g', 'p=1'), 'image': ('img', '5.png')}
        if key == 'U' and fail.get(opt.fail) == (kind, uri.query if kind == 'g' else tail):
            return self.send_error(opt.code, 'Synthetic limit')
        if kind == 'g':
            pages = range(1, total + 1)
            if key == 'U' and opt.split:
                pages = range(5, 9) if uri.query == 'p=1' else range(1, 5)
            body = ('<div id="gdt">' + ''.join(
                f'<div class="gdtl"><a href="{base}/s/{key}/{gid}-{i}">'
                f'<img alt="{i}" src="thumb-320-480-x"></a></div>' for i in pages) + '</div>').encode()
        else:
            n = re.fullmatch(r'(\d+)\.png' if kind == 'img' else rf'{gid}-(\d+)', tail)
            if not n or not 1 <= int(n[1]) <= total:
                return self.send_error(404)
            i = int(n[1])
            if kind == 's':
                body = (f'<div id="i2"><div>{i}.png :: 320 x 480</div>'
                        f'<div class="sn"><div><span>{i}</span></div></div></div>'
                        f'<img src="{base}/img/{key}/{i}.png" style="">'
                        """<a id="loadfail" onclick="nl('local')"></a>""").encode()
            else:
                print(time.time(), 'begin', uri.path, flush=True)
                time.sleep(opt.delay)
                body = image(i, key == 'P')
        self.send_response(200)
        self.send_header('Content-Type', 'image/png' if kind == 'img' else 'text/html')
        self.send_header('Content-Length', str(len(body)))
        self.end_headers()
        self.wfile.write(body)
        if kind == 'img':
            print(time.time(), 'sent', uri.path, flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--port', type=int, default=18571)
    cmd = parser.add_subparsers(dest='action', required=True)
    for name in ('seed', 'audit'):
        p = cmd.add_parser(name)
        p.add_argument('root', type=Path)
        p.add_argument('case', choices=CASES, nargs='+')
        if name == 'seed':
            p.add_argument('--damage', action='store_true', help='generate a damaged D copy')
    cmd.add_parser('rgb').add_argument('page', type=int)
    server = cmd.add_parser('serve')
    server.add_argument('--delay', type=float, default=0)
    server.add_argument('--split', action='store_true', help='paginate U after page 4')
    server.add_argument('--fail', choices=('first', 'next', 'image'))
    server.add_argument('--code', type=int, choices=(429, 509), default=429)
    args = parser.parse_args()
    if not 1024 <= args.port <= 65535:
        parser.error('Use an unprivileged TCP port')
    if args.action == 'rgb':
        print(rgb(args.page))
    elif args.action == 'serve':
        if not 0 <= args.delay <= 120:
            parser.error('Choose a delay in seconds from 0 to 120')
        args.split = args.split or args.fail == 'next'
        with ThreadingHTTPServer(('127.0.0.1', args.port), Handler) as http:
            http.options = args
            print('Ready', args.port, flush=True)
            http.serve_forever()
    else:
        failed = False
        for key in args.case:
            if args.action == 'seed':
                seed(args.root / key, key, args.port, args.damage)
            else:
                result = audit(args.root / key, key)
                print(json.dumps(result))
                failed |= bool(result['errors'])
        raise SystemExit(int(failed))


if __name__ == '__main__':
    main()
