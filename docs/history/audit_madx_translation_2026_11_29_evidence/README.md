# MAD-X translation campaign evidence

The parent record is
[`audit_madx_translation_2026_11_29.md`](../audit_madx_translation_2026_11_29.md).
`collection_manifest.json` maps original scratch paths to retained copies,
their sizes and SHA-256 hashes. Console logs use `.txt` here so they are
committed despite the repository's general `*.log` ignore rule. Failed,
superseded and rejected controls are retained beside successful receipts;
their disposition is stated in the parent and unit reports.

`scratch/` preserves the actual probe drivers and outputs, including their
original absolute paths. Historical report-writing drivers are provenance,
not ordinary validation entry points. Maintained checks use the repository
scripts below. `delivery/` retains the user-output manifest, per-output
diagnostics/configuration receipts and the invalid-input receipt; the full
native Julia delivery is reproducible from the source hashes and lives in
`result/madx_translation_20261129.zip`. `historical_controls.zip` retains
the initial finite-element source study and the superseded all51 classifier
failure. `device_ir/receipt.toml` records all six offline compiler jobs.

## Reproduction

Ordinary installed-package checks need no MAD-X, Python or original owner
inputs. The full gate runs them at four threads, with CUDA active for this
campaign:

```bash
julia --project=. --threads=4 -e 'using Pkg; Pkg.test(julia_args=["--threads=4"])'
```

The gate transcript, requested command, source fingerprint, environment and
completion status are retained in the gate subdirectory identified by the
parent record. A started run is not a pass: its receipt must record a zero
exit code and completed status. The transcript names skipped checks and the
CUDA arm that actually ran. Other Julia jobs and package-cache writers are
kept out of that gate's interval, as the development guide requires.

The complete supplied-input acceptance uses the original files and the
committed independent oracle:

```bash
julia --project=. --threads=4 validation/madx_translation_ptc.jl \
  kinds=portable,esr,hsr \
  esr=/cfs/ad/dxu/Downloads/261129/esr-main-10GeV-HSR275-1IP.seq \
  hsr=/cfs/ad/dxu/Downloads/261129/EIC-HSR-main.zip \
  output=result/madx_translation_repeat.toml

julia --compiled-modules=existing --project=. --threads=4 \
  validation/large_lattice_public_api.jl \
  esr=/cfs/ad/dxu/Downloads/261129/esr-main-10GeV-HSR275-1IP.seq \
  hsr=/cfs/ad/dxu/Downloads/261129/EIC-HSR-main.zip \
  output=result/large_lattice_public_api_repeat
```

Use a quiet host for the second command's cold/warm timing claim. Neither
command runs MAD-X or Python. HSR extraction uses `unzip`; original hashes
must match. The numerical comparator records every tolerance and ratio,
the actually consumed settings, source and emitted checks, and the
initial-value/unstable optics classifications.

The native finite maps have separate offline and active-device checks:

```bash
julia --project=. validation/ptc_finite_length_device_ir.jl
OCTOPUS_REQUIRE_GPU_CONTRACT=1 OCTOPUS_CONTRACT_N=2000 \
  julia --project=. --threads=4 validation/tracking_backend_consistency.jl
```

The first compiles device IR without executing CUDA. The second requires a
visible working device; it fails if that part is skipped. Their scopes
remain distinct from full-machine CPU acceptance.

Oracle regeneration is optional development work. Its exact versioned
commands and provenance are in
[`U3_validation.md`](../audit_madx_translation_2026_11_29_unit_reports/U3_validation.md)
and `validation/README.md`. Regeneration needs the pinned MAD-X/cpymad
toolchain; the translator and native output do not.
