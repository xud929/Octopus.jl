# Planned coverage of the stage 6 neighbour audit

Stage 6 opens reference programs for TrackingTask on CPU shards. Check
that all ranks agree on admission, prepared input, the actual local
references and the following boundary before tracking. Inspect each
changed hunk and the success and failure paths connecting it to callers.
Compare the new launcher cases with one-rank MPICH results. Exercise both
precisions, storage layouts, delayed or failed inputs, continuations and
the neighbours on threads, CUDA and the paired task. Use D6–D11, D16,
T1–5, T7–12 and T14–17 of design/turn_values.md. Recheck the boundary
ratio and local gains against theory/reference_ramp.md section 2 and
theory/programmed_ring.md. Compare stage 5 captures and costs and keep
the separate historical projection. Run the configuration, tracking,
observer and solver checks and finish with the full four-thread gate.

The independent source passes cover admission and exit, the row and
buffer protocol, and launcher tests. The coordinator checks cross-file
behaviour and reproduces leads. This is a targeted review. It excludes
new maps, two programmed live beams, moving surveys, spectral cache
changes, generator checkpoint restart, network scaling, the unrelated
optics and translator machinery and general recovery from user code,
I/O or MPI process failure.
