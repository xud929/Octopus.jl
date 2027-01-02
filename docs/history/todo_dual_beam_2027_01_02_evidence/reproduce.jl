# The same coordinates through a bare Phase6DRep, a coordinate-only Beam and a referenced Beam.
using Octopus, ForwardDiff
const F = ForwardDiff
@show VERSION Threads.nthreads() pkgversion(ForwardDiff) Base.get_extension(Octopus, :OctopusForwardDiffExt)
const ref = ReferenceParticle(; charge=1.0, mc2=1.0e9, E0=3.0e9)
const u = (0.003, 0.002, -0.0001, -0.0003, 0.035, 0.002)
rep(T) = Phase6DRep(map(v -> T[v], u)...)
carrier(::Val{:bare}, T) = (r = rep(T); (r, r))
carrier(::Val{:coordinate}, T) = (r = rep(T); (Beam(r, CPUThreadsBackend), r))
carrier(::Val{:referenced}, T) = (r = rep(T); (Beam(r, CPUThreadsBackend; reference=ref), r))
function row(label, spec)
    for c in (:bare, :coordinate, :referenced)
        obj, r = carrier(Val(c), Octopus.numeric_type(spec))
        before = map(copy, coordinate_arrays(r))
        task = TrackingTask((spec,))
        print(rpad(label, 34), rpad(c, 12))
        try
            execute!(task, obj; turns=1)
            println("pz = ", r.pz[1], "  E0 = ", obj isa Beam && obj.reference !== nothing ? obj.reference.E0 : nothing)
        catch err
            fs = [f for f in stacktrace(catch_backtrace()) if occursin("/src/", string(f.file)) && occursin("Octopus", string(f.file) * pathof(Octopus))]
            fs = [f for f in fs if occursin(r"(Tasks|turn_plan|interface|reference_program|beam_line)\.jl", string(f.file))]
            println(nameof(typeof(err)), " ", first(split(sprint(showerror, err), '\n')), "  at ",
                    isempty(fs) ? "?" : "$(first(fs).func):$(basename(string(first(fs).file))):$(first(fs).line)",
                    "  moved=", map(copy, coordinate_arrays(r)) != before, " next_turn=", task.next_turn[])
        end
        flush(stdout)
    end
end
d = F.Dual(0.01, 1.0); z = F.Dual(0.01, 0.0)
live = TurnValue([0.31]; nominal=0.19, name="phase")
for (s, n) in ((0.01, "numeric"), (d, "dual seeded"), (z, "dual unseeded"), (F.Dual(d, 1.0), "nested"), (F.Dual(d, zero(d)), "nested, zero outer"))
    row("ring " * n, ThinRFCavitySpec(394.0e6; strength=s, gamma0=3.0, phase=0.31))
    row("accelerating " * n, ThinAcceleratingCavitySpec(394.0e6; strength=s, gamma0=3.0, phase=0.31))
    row("crab " * n, ThinCrabCavitySpec(394.0e6; strengthX=(s,), phase=(0.31,)))
end
row("ring live, seeded", ThinRFCavitySpec(394.0e6; strength=d, gamma0=3.0, phase=live))
row("accelerating live, seeded", ThinAcceleratingCavitySpec(394.0e6; strength=d, gamma0=3.0, phase=live))
