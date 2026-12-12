# jl-U1a --project=. u1a_box.jl (unit U1a, 2026-12-11): core.jl's Core.Box detector on the methods of the files U1a
# touched, in seconds (the suite's sweep runs on every Octopus method).
using Octopus
const O = Octopus
has_box(x) = x isa GlobalRef ? (x.mod === Core && x.name === :Box) : x isa Expr ? any(has_box, x.args) : false
files = Set(["rounding_reader.jl", "Track.jl", "phase6d_track.jl", "lattice_magnets.jl", "misalignment.jl", "strong_beam.jl",
             "patch.jl", "radiation.jl", "solenoid.jl", "ref_tilt.jl", "turn_modulated.jl"])
n = 0
for name in names(O; all=true)
    isdefined(O, name) || continue
    f = getfield(O, name)
    f isa Union{Function,Type} || continue
    for m in methods(f)
        m.module === O && basename(String(m.file)) in files || continue
        global n += 1
        ci = try Base.uncompressed_ir(m) catch; nothing end
        ci === nothing && continue
        any(has_box, ci.code) && println("BOX: ", m.name, " @ ", basename(String(m.file)), ":", m.line)
    end
end
println("checked $(n) methods")
