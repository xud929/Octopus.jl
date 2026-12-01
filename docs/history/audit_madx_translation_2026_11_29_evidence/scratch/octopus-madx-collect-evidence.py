"""Archive campaign receipts, preserving original paths and hashes."""
from pathlib import Path
import hashlib
import json
import re
import shutil
import zipfile

repo = Path('/cfs/ad/dxu/Library/Julia/Octopus')
evidence = repo / 'docs/history/audit_madx_translation_2026_11_29_evidence'
evidence.mkdir(parents=True, exist_ok=True)
names = '''
octopus-madx-backend-cpu-20261129.log
octopus-madx-backend-gpu-20261129.log
octopus-madx-expressions-red-20261129.log
octopus-madx-expressions-green-20261129.log
octopus-madx-expressions-green-final-20261129.log
octopus-madx-expressions-green-final2-20261129.log
octopus-madx-expression-oracle.json
octopus-madx-geometry-red-20261129.log
octopus-madx-geometry-red-neighbours-20261129.log
octopus-madx-lattice-survey-red-20261129.log
octopus-madx-geometry-green-neighbours-20261129.log
octopus-madx-geometry-fingerprint.jl
octopus-madx-geometry-baseline.tsv
octopus-madx-geometry-after.tsv
octopus-madx-geometry-baseline.log
octopus-madx-symbolic-probe.jl
octopus-madx-symbolic-probe.log
octopus-madx-symbolic-probe-green.log
octopus-madx-gpu-targeted-core-20261129.log
octopus-madx-gpu-targeted-core2-20261129.log
octopus-madx-integration-red-comment-20261129.log
octopus-madx-integration-targeted-green-20261129.log
octopus-madx-hyperbolic-classifier-root-20261129.log
octopus-madx-public-lattice-probe.jl
octopus-madx-public-lattice-probe.log
octopus-madx-public-large-stage-probe.jl
octopus-madx-public-large-stage-probe.log
octopus-madx-translator-finish-20261129.log
octopus-madx-translator-source-coverage-20261129.tsv
octopus-madx-user-delivery-20261129.log
octopus-madx-user-delivery-verification-20261129.json
octopus-madx-user-source-hashes-20261129.toml
octopus-madx-translator-final-unit-20261129.log
octopus-julia-comment-separators-corrected-20261129.log
octopus_madx_source_hashes_20261129.py
octopus_madx_user_delivery_20261129.jl
octopus_madx_user_delivery_package_20261129.py
octopus_madx_user_delivery_verify_20261129.py
octopus_julia_comment_separators_20261129.jl
octopus-madx-U4-beam-red.log
octopus-madx-U4-beam-red2.log
octopus-madx-U4-probes2.log
octopus-madx-U4-beam-green2.log
octopus-madx-U4-final-probes.log
octopus-madx-U4-final-probes.jl
octopus_ptc_elements_red_cached_20261129.log
octopus_ptc_elements_metadata_final_20261129.log
octopus_ptc_elements_final_targeted_20261129.log
octopus_ptc_elements_device_ir_20261129.log
octopus-large-line-targeted.log
octopus-large-line-targeted2.log
octopus-large-line-targeted3.log
octopus-large-line-targeted4.log
octopus-madx-small-line-perf-probe.jl
octopus-small-line-perf-probe.jl
octopus-small-line-perf-probe.log
octopus-madx-validation-controls.jl
octopus-madx-hyperbolic-repro.jl
octopus-madx-write-U3.py
octopus-madx-collect-evidence.py
'''.split()
sources = {Path('/tmp') / name for name in names}
for pattern in ('octopus-large-line-*', 'octopus-large-lattice-*', 'octopus-large-binding-*',
                'octopus-small-line-perf-probe*', 'octopus-madx-root-configuration-*',
                'octopus-madx-root-gpu-targeted-*'):
    sources.update(Path('/tmp').glob(pattern))
reports = list((repo / 'docs/history/audit_madx_translation_2026_11_29_unit_reports').glob('*.md'))
reports += list((repo / 'docs/history/audit_madx_runtime_2026_11_30_unit_reports').glob('*.md'))
for report in reports:
    for path in re.findall(r'/tmp/[A-Za-z0-9_./-]+', report.read_text()):
        candidate = Path(path.rstrip('.'))
        if candidate.is_file():
            sources.add(candidate)

sources.add(repo / 'result/ptc_finite_length_device_ir/receipt.toml')
sources.add(repo / 'result/large_lattice_public_api/receipt.toml')
delivery = repo / 'result/madx_translation_20261129'
sources.update(delivery.rglob('*.toml'))
rows = []
for source in sorted(sources):
    if not source.is_file():
        continue
    if source.is_relative_to(delivery):
        relative = Path('delivery') / source.relative_to(delivery)
    elif source.parent.name == 'ptc_finite_length_device_ir':
        relative = Path('device_ir') / source.name
    elif source.parent.name == 'large_lattice_public_api':
        relative = Path('large_lattice') / source.name
    else:
        relative = Path('scratch') / source.name
    if relative.suffix == '.log':
        relative = relative.with_suffix('.txt')
    target = evidence / relative
    target.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(source, target)
    payload = target.read_bytes()
    rows.append(dict(original=str(source), archived=str(relative), bytes=len(payload),
                     sha256=hashlib.sha256(payload).hexdigest()))

compressed = [Path('/tmp/octopus-madx-all51-classifier-red.toml'),
              Path('/tmp/octopus-madx-finite-length-study-20261129.zip')]
with zipfile.ZipFile(evidence / 'historical_controls.zip', 'w', zipfile.ZIP_DEFLATED) as bundle:
    for source in compressed:
        if source.is_file():
            bundle.write(source, source.name)
            rows.append(dict(original=str(source), archived='historical_controls.zip!'+source.name,
                bytes=source.stat().st_size, sha256=hashlib.sha256(source.read_bytes()).hexdigest()))

with zipfile.ZipFile(evidence / 'public_lattices.zip', 'w', zipfile.ZIP_DEFLATED) as bundle:
    for source in sorted((repo/'result/large_lattice_public_api').glob('*_translated.jl')):
        bundle.write(source, source.name)
        rows.append(dict(original=str(source), archived='public_lattices.zip!'+source.name,
            bytes=source.stat().st_size, sha256=hashlib.sha256(source.read_bytes()).hexdigest()))

(evidence / 'collection_manifest.json').write_text(json.dumps(dict(
    description='Original paths map to retained campaign receipts; failed and rejected controls are preserved.',
    files=rows), indent=2, sort_keys=True)+'\n')
print(json.dumps(dict(files=len(rows), bytes=sum(row['bytes'] for row in rows), evidence=str(evidence))))
