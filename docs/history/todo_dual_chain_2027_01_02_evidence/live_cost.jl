# Bytes and time of the live chain check per turn, on ordinary numbers. Run on both trees.
using Octopus
const O, F = Octopus, 394e6
tv(x) = TurnValue(fill(x, 64); name="t", nominal=x)
ring(::Type{T}, g) where {T} = ThinRFCavitySpec{T}(F; strength=0.01, gamma0=g, phase=0.2)
ptc(::Type{T}, g) where {T} = RFCavitySpec{T}(; L=0.25, frequency=F, strength=0.01, gamma0=g)
acc(::Type{T}, a) where {T} = ThinAcceleratingCavitySpec{T}(F; strength=a, gamma0=3.0, phase=0.31)
exit(::Type{T}) where {T} = compile_runtime(acc(Float64, 0.01)).gamma1
function measure(label, line, ::Type{T}) where {T}
    r = Phase6DRep(map(v -> T[v], (.003, .002, -.0001, -.0003, .035, .002))...)
    task = TrackingTask(line)
    execute!(task, r)
    chain = O._turn_plan(task).links
    O._end_turn_chain(chain)
    call(c, n) = (for _ in 1:n; O._end_turn_chain(c); end)
    call(chain, 2)
    bytes = @allocated(call(chain, 100)) / 100
    n = bytes == 0 ? 20000 : 200
    time = minimum(@elapsed(call(chain, n)) for _ in 1:30) / n
    go() = execute!(task, r; turns=1, start_turn=0)
    whole = (go(); @allocated go())
    println(rpad("$label $T", 34), " $bytes B per check, $(round(1e9time; sigdigits=3)) ns, execute! $whole B"); flush(stdout)
end
for T in (Float64, Float32)
    measure("two thin rings", (ring(T, tv(3.0)), ring(T, 3.0)), T)
    measure("two PTC cavities", (ptc(T, tv(3.0)), ptc(T, 3.0)), T)
    measure("live station, ring", (acc(T, tv(0.01)), ring(T, exit(T))), T)
end
for n in (31, 33, 40)
    measure("$n thin rings", (ring(Float64, tv(3.0)), ntuple(_ -> ring(Float64, 3.0), n - 1)...), Float64)
end
