# Independent references of the turn-value audit

Two instruments that share no formula with the package. The
[audit](../audit_turn_values_2026_12_22.md) gives their results.

**A programmed ring in physical variables.** `ref.py` tracks position,
momentum in eV, energy and time through a ring with accelerating stations,
ring RF, quadrupoles and correctors, in 40 digits. `gen_cases.py` writes six
rings and their reference coordinates. `run_cases.jl` tracks the same rings
with `TrackingTask`, in both precisions, and also compares windows of
different lengths bit for bit. `compare.py` prints the largest deviation.
Run from the project root, with Python 3, `mpmath` and `numpy`:

```bash
mkdir -p result/ring && cp docs/history/audit_turn_values_2026_12_22_evidence/* result/ring/
python3 -I result/ring/gen_cases.py result/ring result/ring
julia --project=. --threads=4 result/ring/run_cases.jl        # add the word cuda for the GPU
python3 -I result/ring/compare.py result/ring cpu
```

**An element at turn n against a static element.** `oracle.jl` builds a new
static task from the numbers of each turn and compares coordinates and
runtime fields. `oracle_cavities.jl` uses it on the cavities. Its first row
is a control with one number off by 1e-15, and it must report `MISMATCH`.
