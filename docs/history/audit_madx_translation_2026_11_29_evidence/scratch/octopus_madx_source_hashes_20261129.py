"""Prepare untouched original source copies and a manifest for the Julia delivery driver."""
from pathlib import Path
import hashlib
import json
import zipfile

base = Path('/tmp/octopus-madx-user-delivery-sources-20261129')
base.mkdir(exist_ok=True)
archive = Path('/cfs/ad/dxu/Downloads/261129/EIC-HSR-main.zip')
rows = []
with zipfile.ZipFile(archive) as source:
    for info in source.infolist():
        if info.is_dir():
            continue
        relative = Path(info.filename)
        if relative.is_absolute() or '..' in relative.parts:
            raise ValueError('archive path escapes extraction root')
        data = source.read(info)
        target = base / relative
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(data)
        rows.append((info.filename, hashlib.sha256(data).hexdigest()))
output = Path('/tmp/octopus-madx-user-source-hashes-20261129.toml')
with output.open('w') as stream:
    stream.write('format_version = 1\n')
    stream.write('archive_path = ' + json.dumps(str(archive)) + '\n')
    stream.write('archive_sha256 = ' + json.dumps(hashlib.sha256(archive.read_bytes()).hexdigest()) + '\n')
    for name, digest in rows:
        stream.write('\n[[sources]]\nentry = ' + json.dumps(name) + '\nsha256 = ' + json.dumps(digest) + '\n')
print('extracted_files', len(rows), 'manifest', output)
