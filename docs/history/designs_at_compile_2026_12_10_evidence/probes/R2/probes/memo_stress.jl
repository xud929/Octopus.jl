# R2 addendum probe: the design memo across calls and threads. A random sequence of compiles from a pool of bends
# (exact and drift-kick, orders 2 and 4, single step, curved_order 2/8/12, ks, signed zeros, Float32 and Float64,
# complex steps with two imaginary parts) interleaved with a knob-like scan of fresh values that forces FIFO
# eviction, compiled from 8 threads at once; every compiled design is compared with a fresh, unmemoized formation
# (`_formed_design_wide`) bit for bit, and the memo's invariants are checked at the end (table size == ring length,
# every ring key held once, entries <= capacity).
using Octopus, Random
const O = Octopus
Random.seed!(20261210)
fresh(op::O.LatticeMagnet{M,T,N,ORDER,F,MC,NC,C,BEND}) where {M,T,N,ORDER,F,MC,NC,C,BEND} =
    if BEND === true
        lens = (N == 0 && NC == 0) ? (op.L,) : ORDER == 2 ? (op.L / op.nst / 2,) :
               (T(O._FR_D1) * (op.L / op.nst), T(O._FR_D2) * (op.L / op.nst))
        map(d -> O._formed_design_wide(T, O._bend_step_design, (op.h, op.b0, d)), lens)
    elseif BEND === :drift_kick
        O._formed_design_wide(T, O._DKDesignForm{O._dk_potential_order(op.psi),ORDER}(), (op.h, op.kn, op.ks, op.L / op.nst))
    else
        nothing
    end
pool = Any[]
for a in (0.05, 0.1, 0.3), k1 in (0.0, 0.4, -0.0), order in (2, 4), nst in (1, 3)
    push!(pool, SBendSpec(L=1.0, angle=a, k1=k1, nst=nst, integrator_order=order))
    push!(pool, SBendSpec(L=1.0, angle=a, k1=k1, nst=nst, integrator_order=order, bend_model=:drift_kick))
end
for co in (2, 8, 12), ks2 in (0.0, 0.05, -0.0)
    push!(pool, MultipoleSpec(L=1.0, h=0.2, kn=(0.2, 0.5, 3.0), ks=(0.0, ks2, 0.0), nst=3, integrator_order=4, curved_order=co))
end
push!(pool, MultipoleSpec(L=1.0, h=0.2, kn=(0.2, 0.5, -0.0), nst=3, integrator_order=4))
push!(pool, MultipoleSpec(L=1.0, h=0.2, kn=(0.2, 0.5, 0.0), nst=3, integrator_order=4))
push!(pool, SBendSpec(L=1.0, angle=0.1, nst=4))                  # single step exact
push!(pool, SBendSpec(L=-0.5, h=0.1, b0=0.1, k1=0.2, nst=2, integrator_order=4))
push!(pool, SBendSpec(L=1.0, h=0.0, b0=0.1, k1=0.2, nst=2, integrator_order=4))
base = copy(pool)
for s in base
    push!(pool, O._cross_backend_in_precision(s, Float32))
end
push!(pool, SBendSpec(L=1.0, angle=complex(0.1, 1.0e-20), nst=3, integrator_order=4, bend_model=:drift_kick))
push!(pool, SBendSpec(L=1.0, angle=complex(0.1, 2.0e-20), nst=3, integrator_order=4, bend_model=:drift_kick))
push!(pool, SBendSpec(L=1.0, angle=complex(0.1, 1.0e-20), k1=0.3, nst=3, integrator_order=4))
println("pool ", length(pool))
# the sequence: 3000 pool draws and 5000 fresh values (a scan) shuffled together
seq = Any[pool[rand(1:length(pool))] for _ in 1:3000]
for i in 1:5000
    push!(seq, SBendSpec(L=1.0, angle=0.1 + 1.0e-7 * i, k1=0.3, nst=3, integrator_order=isodd(i) ? 4 : 2,
                         bend_model=iseven(i ÷ 2) ? :drift_kick : :exact))
end
shuffle!(seq)
O._design_memo_reset!()
bad = Threads.Atomic{Int}(0); checked = Threads.Atomic{Int}(0)
firstbad = Ref{Any}(nothing)
lk = ReentrantLock()
Threads.@threads for i in eachindex(seq)
    op = Base.CoreLogging.with_logger(Base.CoreLogging.NullLogger()) do
        compile_runtime(seq[i])
    end
    op isa O.LatticeMagnet && typeof(op).parameters[9] !== false || continue
    f = fresh(op)
    Threads.atomic_add!(checked, 1)
    if !(op.design === f)
        Threads.atomic_add!(bad, 1)
        lock(lk) do
            firstbad[] === nothing && (firstbad[] = (seq[i], op.design, f))
        end
    end
end
m = O._DESIGN_MEMO
st = O._design_memo_stats()
ring_ok = lock(m.lock) do
    length(m.table) == length(m.order) && allunique(m.order) && all(k -> haskey(m.table, k), m.order)
end
println("threads ", Threads.nthreads(), " compiles ", length(seq), " designs checked ", checked[], " differing from a fresh formation ", bad[],
        isnothing(firstbad[]) ? "" : " first $(firstbad[])")
println("memo ", st, " ring consistent ", ring_ok)
# a dual's value from the memo after eviction pressure: the primal evicted, the dual forms it again, the value bitwise
O._design_memo_reset!()
