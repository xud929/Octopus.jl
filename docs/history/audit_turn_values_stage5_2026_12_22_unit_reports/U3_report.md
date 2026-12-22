# U3 — Execution and recorded turns

Independent source review of the working diff over `0ed87248` before
corrections. Full reads of src/tasks/Tasks.jl 1630–2674 and
turn_record.jl 1–272. Targeted reads of beam transitions, positions,
cache keys, preflight, segments and output admission in Tasks and the
related reference_program, turn_plan, turn_buffer, turn_segments,
RunArtifact, BeamObservers, beam_line, rf_cavity, strong_beam,
turn_modulated, Track, phase6d_track, strong_beam_track, turn_values
and Beam sources. Compared with the programmed ring note, D3–4, D7–8,
D11, the public API and reference, observer and CUDA tests. No
Julia, device, benchmark or independent RF derivation by U3.

## Leads for verification

1. Moderate. Without an artifact, Tasks.jl at 2240 admits output
   before the closure check at 2306. A mismatch could leave three
   receipts while no particle tracked. See `neighbors.jl`.
2. Moderate. Tasks.jl at 1818 writes the reference completion before
   the fallible loss-position walk. Inject the existing spoiled-length
   observer in a programmed ring as in `neighbors.jl`. Check that a
   failed window keeps its starting energy and incomplete status.
3. Moderate. The probe and luminosity binds at Tasks.jl 2198 and
   2158 precede a possible recompile at 2285. A hook could silently
   give a one-metre probe position on a two-metre orbit. See `clock.jl`.

The fast path excludes programs. The general loop uses the external
boundary only without the programmed stations. The recorded row follows
the last segment, before task observers. Recompile checks identity,
preserves buffered inputs and rebinds the recorder slots. Preflight keys
distinguish masks and empty storage. A separate question for later
testing concerns strong_beam_track.jl 659. Zero CUDA blocks return
without setting the Gaussian luminosity. Test an empty representation
after a nonempty run on the same task.
