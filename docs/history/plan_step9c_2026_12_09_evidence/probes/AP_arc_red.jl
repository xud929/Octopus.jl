# Item 1 red probe: arc walks after a compiled runtime object (run on 362b5f2 and on the fix).
using Octopus, Test
const O = Octopus
cav() = ThinRFCavitySpec(400.8e6; voltage=12.0e6, e0=10.0e9, mc2=PMASS_EV, name="CAV")
rep() = Phase6DRep([1.0e-4], [0.0], [1.0e-4], [0.0], [1.0e-3], [1.0e-3])
function run(elements)
    t = TrackingTask(elements)
    r = rep(); execute!(t, r; turns=1)
    ops = O._physics_line(t.runtime_entries_cache[][1])
    cavop = only(filter(o -> o isa O.ThinRFCavity, collect(ops)))
    return cavop.ds_turn, Array(r.z)[1], Array(r.pz)[1]
end
spec_line = (DriftSpec(L=2.0), cav(), DriftSpec(L=3.0))
rt_line = (compile_runtime(DriftSpec(L=2.0)), cav(), DriftSpec(L=3.0))
ds_s, z_s, pz_s = run(spec_line)
println("spec-only line:      ds_turn = ", ds_s, "  z = ", z_s, "  pz = ", pz_s)
try
    ds_r, z_r, pz_r = run(rt_line)
    println("compiled drift ahead: ds_turn = ", ds_r, "  z = ", z_r, "  pz = ", pz_r)
    println("difference: dz = ", z_r - z_s, "  dpz = ", pz_r - pz_s, "  (ds_turn missing ", ds_s - ds_r, " m)")
catch e
    println("compiled drift ahead: REFUSED: ", sprint(showerror, e))
end
# aperture_s after a compiled drift
println("aperture_s after compiled 2 m drift: ", O._aperture_s_positions((compile_runtime(DriftSpec(L=2.0)), ApertureSpec(x_limit=1.0e-3, name="A"))))
mktempdir() do dir
    p = joinpath(dir, "a.h5")
    r = Phase6DRep([1.0e-4, 5.0e-3], [0.0, 0.0], [0.0, 0.0], [0.0, 0.0], [0.0, 0.0], [0.0, 0.0])
    try
        execute!(TrackingTask((compile_runtime(DriftSpec(L=2.0)), ApertureSpec(x_limit=1.0e-3, name="A"), DriftSpec(L=1.0)); artifact=RunArtifact(p)), r; turns=1)
        O.HDF5.h5open(p, "r") do f
            println("artifact /losses aperture_s: ", haskey(f, "losses") ? [ (k, read(O.HDF5.attributes(f["losses"])[k])) for k in keys(O.HDF5.attributes(f["losses"]))] : "no losses group",
                    " datasets: ", haskey(f, "losses") ? keys(f["losses"]) : nothing)
            haskey(f["losses"], "aperture_s") && println("aperture_s dataset = ", read(f["losses/aperture_s"]))
        end
    catch e
        println("aperture artifact run: REFUSED: ", sprint(showerror, e))
    end
    # probe s after a compiled drift
    p2 = joinpath(dir, "p.h5")
    execute!(TrackingTask((compile_runtime(DriftSpec(L=2.0)), ScheduledObserver(MomentObserver(; name="P", orders=1)), DriftSpec(L=1.0)); artifact=RunArtifact(p2)), rep(); turns=1)
    println("probe s after compiled 2 m drift: ", read(TaskOutput(p2), :moments; name="P").s)
end
