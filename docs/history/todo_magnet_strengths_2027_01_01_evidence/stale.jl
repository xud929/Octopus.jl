# Negative control for the cache check. Replay the same block after
# replacing its setter call in memory with a write that skips the epoch.
using Octopus, Test
include(abspath("test/suite_structure.jl"))
path = joinpath("test","suite","turn_modulation.jl")
source = read(path,String)
call = "set_param!(q,slot,(0.,g))"
@assert count(call,source) == 1
broken = replace(source,call => "params(q)[slot] = (0.,g)")
units = suite_units(broken; filename=path)
for name in ("_tv_coordinates","Thick magnet tuple updates reach cached static and live lines")
    Core.eval(Main,only(u.expr for u in units if u.name == name))
end
