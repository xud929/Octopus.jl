# Stage 4B-2 probe (OCTOPUS_EXTRACT_PRELUDE for test/run_extracted_testsets.jl; nothing in src/ changes).
# Logs, per executed call, one stdout line "PROBE4B2 | <innermost testset> | <what> | <values>":
#  * every kick-scale and luminosity-scale helper the strong-strong solvers call (the value returned, bit exact,
#    and whether the solver's own field was set), wrapped by a MORE SPECIFIC method that `invoke`s the original;
#  * every 4-argument `collide!(solver::S, b1, b2, ::Type{B})` (each concrete method found by reflection gets a
#    wrapper narrowing the beams to `Beam{B}`, which no other method shares, so no ambiguity is introduced):
#    the luminosity returned and the SHA-256 of both beams' coordinates after the call;
#  * every `execute!(::StrongStrongTask, b1, b2)`: the SHA-256 of both beams after the call.
# The before run (fixtures as on HEAD) and the after run (fixtures moved) are compared per block as multisets.
# Allocation pins inside the probed testsets measure the probe too, so they are not judged under it.
using Octopus, SHA, Test, Logging   # Logging: the suite driver has it in Main (with_logger in a probed block)
const _P4B2_LOCK = ReentrantLock()
function _p4b2(parts...)
    ts = try
        Test.get_testset().description
    catch
        "?"
    end
    line = string("PROBE4B2 | ", ts, " | ", join(parts, " | "))
    lock(_P4B2_LOCK) do
        println(stdout, line)
    end
    return nothing
end
_p4b2_bits(x::AbstractFloat) = string(typeof(x), ":", repr(x))
_p4b2_bits(x::Tuple) = join(map(_p4b2_bits, x), ",")
_p4b2_bits(x) = repr(x)
function _p4b2_digest(b)
    io = IOBuffer()
    for a in coordinate_arrays(b.rep)
        h = Array(a)
        write(io, reinterpret(UInt8, h))
    end
    return bytes2hex(sha256(take!(io)))[1:16]
end
_p4b2_given(s, f) = hasproperty(s, f) && getproperty(s, f) !== nothing ? "given" : "derived"
@eval Octopus function _strong_strong_kbb1(solver, beam1::Beam, beam2::Beam)
    v = invoke(_strong_strong_kbb1, Tuple{Any,Any,Any}, solver, beam1, beam2)
    Main._p4b2("kbb1", nameof(typeof(solver)), Main._p4b2_given(solver, :kbb1), Main._p4b2_bits(v)); v
end
@eval Octopus function _strong_strong_kbb2(solver, beam1::Beam, beam2::Beam)
    v = invoke(_strong_strong_kbb2, Tuple{Any,Any,Any}, solver, beam1, beam2)
    Main._p4b2("kbb2", nameof(typeof(solver)), Main._p4b2_given(solver, :kbb2), Main._p4b2_bits(v)); v
end
@eval Octopus function _strong_strong_luminosity_scales(solver, beam1::Beam, beam2::Beam, s1, s2)
    v = invoke(_strong_strong_luminosity_scales, Tuple{Any,Any,Any,Any,Any}, solver, beam1, beam2, s1, s2)
    Main._p4b2("lumscales", nameof(typeof(solver)), Main._p4b2_given(solver, :luminosity_scale), Main._p4b2_bits(v)); v
end
@eval Octopus function _pic_luminosity_scale(solver::PICPoissonSolver, beam1::Beam, beam2::Beam)
    v = invoke(_pic_luminosity_scale, Tuple{PICPoissonSolver,Any,Any}, solver, beam1, beam2)
    Main._p4b2("piclum", Main._p4b2_given(solver, :luminosity_scale), Main._p4b2_bits(v)); v
end
@eval Octopus function _spectral_luminosity_scale(solver, beam1::Beam, beam2::Beam, s1, s2)
    v = invoke(_spectral_luminosity_scale, Tuple{Any,Any,Any,Any,Any}, solver, beam1, beam2, s1, s2)
    Main._p4b2("speclum", Main._p4b2_given(solver, :luminosity_scale), Main._p4b2_bits(v)); v
end
@eval Octopus function _pic_kbb1(solver::PICPoissonSolver, beam1::Beam, beam2::Beam)
    v = invoke(_pic_kbb1, Tuple{PICPoissonSolver,Any,Any}, solver, beam1, beam2)
    Main._p4b2("pickbb1", Main._p4b2_given(solver, :kbb1), Main._p4b2_bits(v)); v
end
@eval Octopus function _pic_kbb2(solver::PICPoissonSolver, beam1::Beam, beam2::Beam)
    v = invoke(_pic_kbb2, Tuple{PICPoissonSolver,Any,Any}, solver, beam1, beam2)
    Main._p4b2("pickbb2", Main._p4b2_given(solver, :kbb2), Main._p4b2_bits(v)); v
end
# The 4-argument collide! methods, found by reflection.
const _P4B2_COLLIDES = Any[]
for m in methods(Octopus.collide!)
    sig = Base.unwrap_unionall(m.sig)
    ps = sig.parameters
    length(ps) == 5 || continue
    S, B1, B2, BT = ps[2], ps[3], ps[4], ps[5]
    # The solver types are parametric, so a method's solver slot is a UnionAll; a concrete solver family is
    # one whose unwrapped type is not abstract.
    (S isa Union{DataType,UnionAll} && !Base.has_free_typevars(S) && !Base.has_free_typevars(ps[5]) &&
     !isabstracttype(Base.unwrap_unionall(S)) && B1 === Octopus.Beam && B2 === Octopus.Beam) || continue
    (BT isa DataType && BT <: Type && length(BT.parameters) == 1 && BT.parameters[1] isa DataType) || continue
    X = BT.parameters[1]
    push!(_P4B2_COLLIDES, (S, X))
    @eval Octopus function collide!(solver::$S, beam1::Beam{$X}, beam2::Beam{$X}, backend::Type{$X})
        v = invoke(collide!, Tuple{$S,Beam,Beam,Type{$X}}, solver, beam1, beam2, backend)
        Main._p4b2("collide", $(string(nameof(Base.unwrap_unionall(S)))), $(string(nameof(X))), Main._p4b2_bits(v),
                   Main._p4b2_digest(beam1), Main._p4b2_digest(beam2)); v
    end
end
@eval Octopus function execute!(task::StrongStrongTask, beam1::Beam{CPUThreadsBackend}, beam2::Beam{CPUThreadsBackend}; kwargs...)
    r = invoke(execute!, Tuple{StrongStrongTask,Beam,Beam}, task, beam1, beam2; kwargs...)
    Main._p4b2("execute", Main._p4b2_digest(beam1), Main._p4b2_digest(beam2)); r
end
println("PROBE4B2 prelude: wrapped collide! for ", length(_P4B2_COLLIDES), " (solver, backend) pairs: ",
        join(("$(nameof(Base.unwrap_unionall(s)))/$(nameof(x))" for (s, x) in _P4B2_COLLIDES), ", "))
# Positive control: one wrapped collide logs a scale line and a collide line.
let rep() = Phase6DRep([1.0e-4 * sin(0.7i) for i in 1:64], zeros(64), [1.0e-4 * cos(0.3i) for i in 1:64], zeros(64),
                       [1.0e-2 * sin(1.1i) for i in 1:64], zeros(64))
    mk() = Beam{CPUThreadsBackend,BeamParams{Float64},Phase6DRep{Vector{Float64}}}(BeamParams{Float64}(npart=64), rep())
    path = tempname()
    open(path, "w") do io
        redirect_stdout(io) do
            collide!(GaussianPoissonSolver(kbb1=1.0e-6, kbb2=1.0e-6, luminosity_scale=1.0), mk(), mk(), CPUThreadsBackend)
        end
    end
    got = read(path, String)
    hits = map(w -> occursin("| $(w) |", got), ("kbb1", "kbb2", "lumscales", "collide"))
    println("PROBE4B2 POSITIVE CONTROL: ", all(hits) ? "ok" : "FAILED", " ", hits)
end
