#!/usr/bin/env python3
"""Ruling 47, the BOTH site: validation/beam_optics_interface_consistency.jl's make_beam passed `sigma` and `emit`
together to Beam (one of them nothing). Now each arm passes exactly one size keyword; the `sigma` arm stays the
script's subject (the deprecated spelling, kept and listed by the stage-7 record), the `emit` arm is the
migrated spelling it is compared with."""
p = "/cfs/ad/dxu/Library/Julia/Octopus/validation/beam_optics_interface_consistency.jl"
s = open(p).read()
old = '''function make_beam(backend, alpha; sigma=SIGMA, emit=nothing)
    set_global_rng!(seed=0x12345678, method=:philox)
    return Beam(N, backend, Float64; beta=BETA, alpha, sigma, emit,
                cutoff=Inf, rng_id=17)
end
'''
new = '''# One size keyword per arm (API migration stage 7, ruling 47): the `sigma` arm is this script's subject, the
# deprecated spelling kept here by the ruling and listed by the stage-7 record (`sigma` beside `emit` is refused
# by `Beam` since stage 3, so the two arms are two calls); the `emit` arm is the migrated spelling the
# consistency check compares it with (`EMIT = SIGMA .^ 2 ./ BETA`, bitwise round trip in Float64).
function make_beam(backend, alpha; sigma=nothing, emit=nothing)
    (sigma === nothing) == (emit === nothing) && throw(ArgumentError("make_beam: give exactly one of sigma and emit"))
    set_global_rng!(seed=0x12345678, method=:philox)
    sigma === nothing && return Beam(N, backend, Float64; beta=BETA, alpha, emit, cutoff=Inf, rng_id=17)
    return Beam(N, backend, Float64; beta=BETA, alpha, sigma, cutoff=Inf, rng_id=17)  # sigma kept: the script's subject (API migration stage 7 table)
end
'''
assert s.count(old) == 1
s = s.replace(old, new)
calls = [("make_beam(backend, ALPHA_XY))", "make_beam(backend, ALPHA_XY; sigma=SIGMA))"),
         ("sigma_beam = arrays_on_cpu(make_beam(backend, ALPHA_ZERO_Z))", "sigma_beam = arrays_on_cpu(make_beam(backend, ALPHA_ZERO_Z; sigma=SIGMA))"),
         ("emit_beam = arrays_on_cpu(make_beam(backend, ALPHA_ZERO_Z; sigma=nothing, emit=EMIT))", "emit_beam = arrays_on_cpu(make_beam(backend, ALPHA_ZERO_Z; emit=EMIT))"),
         ("make_beam(backend, (ALPHA_XY..., ALPHA_Z)))", "make_beam(backend, (ALPHA_XY..., ALPHA_Z); sigma=SIGMA))")]
for old, new in calls:
    assert s.count(old) == 1, old
    s = s.replace(old, new)
# the `shared` arm (line 67): the same call as `legacy` with the z alpha zero; keep it on the sigma arm explicitly
old = "shared = arrays_on_cpu(make_beam(backend, ALPHA_ZERO_Z))"
assert s.count(old) == 1
s = s.replace(old, "shared = arrays_on_cpu(make_beam(backend, ALPHA_ZERO_Z; sigma=SIGMA))")
open(p, "w").write(s)
print("BOTH site: one size keyword per arm; sigma arm kept as the subject")
