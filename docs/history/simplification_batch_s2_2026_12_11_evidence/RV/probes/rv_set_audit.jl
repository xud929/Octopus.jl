# numactl --cpunodebind=1 --membind=1 jl-RV --project=. --threads=4 rv_set_audit.jl (reviewer RV, 2026-12-12): the instance
# set (`_rounding_instances`) on this tree, structurally, both precisions. (1) The rows whose compiled line is only
# markers (unit U5 compiles a misaligned marker to the bare marker): their labels and what they compile to. (2) Every
# misalignment frame the set holds: its pitch sine and transverse offset, so the pitched-frame and translation
# declarations' edges can be read against the rows on each side. (3) The suite's witness table
# (`ROUNDING_DECLARATION_WITNESSES`, test/suite/common.jl) against the declarations: for each entry the precisions it
# lists beside the precisions its inside row's declaration bounds (`_declared_in`). (4) The rows below 3 turns and the
# rows with an aperture.
using Octopus, Logging, Printf, Test, LinearAlgebra, Random
const O = Octopus
println("# tree $(readchomp(`git -C $(pkgdir(Octopus)) rev-parse HEAD`)), threads $(Threads.nthreads())")
# the witness table, parsed out of test/suite/common.jl (the file is not standalone) and evaluated alone
let ex = Meta.parseall(read(joinpath(pkgdir(Octopus), "test", "suite", "common.jl"), String))
    w = only(a for a in ex.args if a isa Expr && a.head === :const && a.args[1].args[1] === :ROUNDING_DECLARATION_WITNESSES)
    eval(w)
end
inner_ops(ops) = begin
    out = Any[]
    for op in ops
        x = op
        while x isa Union{O.MisalignedElement,O.RefTilted,O.TurnModulated}
            push!(out, x); x = getfield(x, :inner)
        end
        x isa O.CompositeLine ? append!(out, inner_ops(O._element_boundary_plan(x))) : push!(out, x)
    end
    out
end
for T in (Float64, Float32)
    inst = with_logger(() -> O._rounding_instances(T), NullLogger())
    println("## $(T): $(length(inst)) rows, $(count(r -> r.arms === :cpu, inst)) on the CPU arm alone")
    # (1)
    for r in inst
        ops = O._rounding_compiled_ops(r.element)
        all(op -> op isa O.Marker, ops) || continue
        println("(1) only markers: ", r.label, " -> ", join(unique(string(nameof(typeof(op))) for op in ops), ", "))
    end
    # (2)
    frames = Tuple{String,Float64,Float64}[]
    for r in inst, op in inner_ops(O._rounding_compiled_ops(r.element))
        op isa O.MisalignedElement || continue
        off = maximum(abs(Float64(real(v))) for v in (op.oin[1], op.oin[2], op.oout[1], op.oout[2]))
        push!(frames, (r.label, Float64(O._frame_pitch_sine(op)), off))
    end
    above_pitch = [f for f in frames if f[2] > 0.01]
    above_off = [f for f in frames if f[3] > 0.01]
    @printf("(2) %d misalignment frames; pitch sine: largest %.4g (%s); %d above 0.01; offset: largest %.4g, %d above 0.01 m\n",
            length(frames), maximum(f -> f[2], frames), frames[argmax([f[2] for f in frames])][1], length(above_pitch),
            maximum(f -> f[3], frames), length(above_off))
    for f in sort(frames; by = f -> -f[2])[1:min(6, end)]
        @printf("      pitch %.4g offset %.4g  %s\n", f[2], f[3], f[1])
    end
    # (3)
    by_label = Dict(r.label => r for r in inst)
    for (regime, w) in sort!(collect(ROUNDING_DECLARATION_WITNESSES); by=first)
        i = T === Float64 ? 1 : 2
        lab = w.inside[i]
        listed = T in w.precisions
        isempty(lab) && (lab = w.inside[3 - i])
        r = by_label[lab]
        ds = [d for (_, d) in O._rounding_declared_members(O._rounding_compiled_ops(r.element), T) if occursin(regime, d.regime)]
        # the declaration as the op states it, read in either precision (a declaration not in T has no member in T)
        dsany = [d for TT in (Float64, Float32) for (_, d) in O._rounding_declared_members(O._rounding_compiled_ops(r.element), TT) if occursin(regime, d.regime)]
        bounds_T = isempty(dsany) ? "?" : string(O._declared_in(first(dsany), T))
        println("(3) $(T) \"$(first(regime, 70))\": the table lists $(T): $(listed); its inside row's declaration bounds $(T): $(bounds_T)",
                listed == (bounds_T == "true") ? "" : "  <-- DIFFERS")
    end
    # (4)
    short = [r for r in inst if r.turns < 3]
    println("(4) rows below 3 turns: ", length(short), "; ", join(("$(r.label) ($(r.turns))" for r in short), "; "))
    println("(4) rows with an aperture: ", join((r.label for r in inst if r.aperture), "; "))
end
