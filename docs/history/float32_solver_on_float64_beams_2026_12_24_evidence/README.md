# Measurements behind the Float32 solver on Float64 beams

The [record](../float32_solver_on_float64_beams_2026_12_24.md) quotes these.
All ran on one RTX 4500 Ada with Julia 1.12.4 and four threads. Each `.txt`
is the output of the script of the same name, with warnings removed. Run a
script from the project root with `julia --project=. --threads=4 <script>`.

| Script | What it measures |
|---|---|
| `probe.jl` | One collision in Float64 and in Float32: time, and the error of the kick beside the errors the solver already has. |
| `profile.jl` | Where the time of a PIC collision goes, by GPU kernel. |
| `lattice.jl` | The emittance drift of a linear map in each type, no collision. |
| `mixed_kernels.jl` | The real PIC kernels in Float64, Float32 and with Float64 coordinates and Float32 arithmetic, on particles as they are and ordered by slice. |
| `workcopy.jl` | The prototype of the work copy. `workcopy.txt` is the first version, with a full sort and pz in the copy. `workcopy2.txt` is the second, and only the second matches the script. |
| `built.jl` | The implementation: agreement with the all-Float32 collision on the CPU, error and one timing on the GPU. |
| `repeat.jl` | The turn times quoted in the record, five new tasks each. |
| `validation/float32_solver_emittance_growth.jl` | `growth_gaussian.txt` and `growth_pic.txt`, with N=1024000, turns=2000 and seeds=3. |

`probe.jl` and the prototypes predate the implementation and also run on it.
`probe.txt` has one odd time, 289 ms for Float32 PIC with 2.56 million
electrons. `profile.txt` repeats that case twice at 178 to 180 ms.

[review.md](review.md) is the independent review of the change. Its probes were not
kept. The suite's new tests cover what it found.
