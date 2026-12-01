from pathlib import Path
import hashlib
import zipfile

root = Path('/cfs/ad/dxu/Library/Julia/Octopus/result/madx_translation_20261129')
readme_payload = 'Native Octopus lattice delivery, 2026-11-29\n\nUse the current Octopus checkout as the Julia project. MAD-X and Python are\nnot required to load these Julia lattices. For example, from this folder:\n\n  julia --project=/path/to/Octopus -e \'machine = include("esr.jl"); lattice = only(machine.lattices)\'\n\nThere are 12 translated scripts: ESR and 11 valid HSR scenarios. Each script\nhas a same-basename TOML file recording its source hashes, actual integration\nconfiguration, reference particle, diagnostics and unchanged-code structural\nroundtrip. manifest.toml indexes the files and hashes.\n\nMATCH, SURVEY, TWISS and related workflows are indicated in diagnostics and\nwere not executed or translated. The lattice contains supplied pre-match\nsettings. Run native Octopus analysis on the resulting lattice. Some HSR\npre-match periodic optics are unstable; this does not define stable Twiss\nparameters. The tracked PTC validation campaign records that classification.\n\nThe low-energy HSR scenario is not translated: its source references ir12_lo\nand ir02s_lo, which the supplied archive does not define. Its separate TOML\nreceipt is under invalid/. No replacement geometry was invented.\n'
readme = root / 'README.txt'
if not readme.exists() or readme.read_text() != readme_payload:
    readme.write_text(readme_payload)
files = sorted(path for path in root.rglob('*') if path.is_file() and path.name != 'SHA256SUMS')
checksums = ''.join(hashlib.sha256(path.read_bytes()).hexdigest() + '  ' + path.relative_to(root).as_posix() + '\n' for path in files)
checksum_path = root / 'SHA256SUMS'
if not checksum_path.exists() or checksum_path.read_text() != checksums:
    checksum_path.write_text(checksums)
with zipfile.ZipFile(root.with_suffix('.zip'), 'w', compression=zipfile.ZIP_DEFLATED, compresslevel=6) as archive:
    for path in sorted(root.rglob('*')):
        if path.is_file():
            archive.write(path, path.relative_to(root.parent).as_posix())
print(root.with_suffix('.zip'))
