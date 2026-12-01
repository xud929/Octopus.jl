"""Independently check native delivery manifests, source hashes and bundle CRC."""
from pathlib import Path
import hashlib
import json
import tomllib
import zipfile

project = Path('/cfs/ad/dxu/Library/Julia/Octopus')
root = project / 'result/madx_translation_20261129'
manifest = tomllib.loads((root / 'manifest.toml').read_text())
def digest(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()
for source in manifest['original_inputs']:
    assert digest(source['path']) == source['sha256']
for source in manifest['translator_sources']:
    assert digest(project / source['path']) == source['sha256']
counts = {'translated': 0, 'source_error': 0}
for item in manifest['outputs']:
    counts[item['status']] += 1
    if item['status'] == 'translated':
        assert digest(root / item['julia_file']) == item['julia_sha256']
        assert digest(root / item['diagnostics_file']) == item['diagnostics_sha256']
        detail = tomllib.loads((root / item['diagnostics_file']).read_text())
        assert detail['emitted_julia_sha256'] == item['julia_sha256']
        assert detail['native_julia_roundtrip'] == 'passed'
    else:
        assert digest(root / item['error_receipt']) == item['error_receipt_sha256']
assert counts == {'translated': 12, 'source_error': 1}
bundle = root.with_suffix('.zip')
with zipfile.ZipFile(bundle) as archive:
    assert archive.testzip() is None
receipt = dict(translated=12, source_errors=1, native_julia_roundtrips=12,
    original_input_hashes_unchanged=True, translator_source_hashes_current=True,
    all_manifest_hashes_valid=True, bundle_crc_pass=True,
    manifest=str(root / 'manifest.toml'), manifest_sha256=digest(root / 'manifest.toml'),
    bundle=str(bundle), bundle_sha256=digest(bundle), bundle_bytes=bundle.stat().st_size,
    files=sum(path.is_file() for path in root.rglob('*')))
Path('/tmp/octopus-madx-user-delivery-verification-20261129.json').write_text(json.dumps(receipt, indent=2) + '\n')
print(json.dumps(receipt, indent=2))
