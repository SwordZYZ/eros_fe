// Synthetic, local-only data. The hash identifies no downloaded torrent.
const baselineGid = '950000001';
const baselineToken = 'baselocal1';
const baselineTitle = 'EROS iOS baseline — Fixed Local Gallery';
const baselineHash = '0123456789abcdef0123456789abcdef01234567';
const baselineMagnet = 'magnet:?xt=urn:btih:$baselineHash';
const baselineTorrentData = <String, dynamic>{
  'hash': baselineHash,
  'name': 'baseline-fixed-local.torrent',
  'posted': '2026-01-01 00:00',
  'sizeText': '1.00 MiB',
  'seeds': '3',
  'peerd': '0',
  'downloads': '1',
  'uploader': 'Baseline Local Fixture',
};
