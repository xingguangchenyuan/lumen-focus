"""Verify bundled offline resources and checksum of a Lumen Focus APK."""
import argparse
import hashlib
import json
from pathlib import Path
import zipfile

parser = argparse.ArgumentParser()
parser.add_argument('apk', type=Path)
args = parser.parse_args()
with zipfile.ZipFile(args.apk) as archive:
    names = set(archive.namelist())
    prefix = 'assets/flutter_assets/assets/'
    audio = [name for name in names if name.startswith(prefix + 'audio/') and name.endswith('.wav')]
    wallpapers = [name for name in names if name.startswith(prefix + 'wallpapers/') and name.endswith('.jpg')]
    if len(audio) != 14 or len(wallpapers) != 28:
        raise SystemExit(f'Unexpected media counts: {len(audio)} audio / {len(wallpapers)} images')
    for family in ('BarlowSemiCondensed-Medium.ttf', 'InstrumentSans.ttf'):
        if prefix + 'fonts/' + family not in names:
            raise SystemExit('Missing font: ' + family)
    abis = sorted({name.split('/')[1] for name in names if name.startswith('lib/') and name.endswith('/libflutter.so')})
    for abi in abis:
        if f'lib/{abi}/libsqlite3.so' not in names:
            raise SystemExit('Missing SQLite native library: ' + abi)
    if not abis:
        raise SystemExit('No Flutter native libraries')
print(json.dumps({
    'file': str(args.apk), 'bytes': args.apk.stat().st_size,
    'sha256': hashlib.file_digest(args.apk.open('rb'), 'sha256').hexdigest(),
    'abis': abis, 'audioFiles': len(audio), 'wallpaperFilesIncludingThumbnails': len(wallpapers),
    'offlineResourceCheck': 'passed',
}, ensure_ascii=False, indent=2))
