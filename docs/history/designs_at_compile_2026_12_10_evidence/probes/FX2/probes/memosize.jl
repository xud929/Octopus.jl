# FX2 probe: the memo's memory per entry (Base.summarysize of the table and the key ring), filled with the largest
# designs (exact bends at order 4 and drift-kick bodies with the curved potential at order 4, in both precisions),
# and a long knob scan of a bend's strength through the process memo: entries, evictions, resident size.
using Octopus, Printf
const O = Octopus
m = O._DesignMemo(256)
for i in 1:64
    a = 0.1 + 1.0e-6 * i
    for T in (Float64, Float32)
        h = T(a); L = T(1.0)
        hs = L / T(3)
        O._memoized_design(m, T, O._bend_step_design, (h, h, T(O._FR_D1) * hs))
        O._memoized_design(m, T, O._DKDesignForm{3,4}(), (h, (h, T(0.3), T(2.0)), (zero(T), zero(T), zero(T)), hs))
    end
end
st = O._design_memo_stats(m)
bytes = Base.summarysize(m.table) + Base.summarysize(m.order)
@printf("private memo: %d entries, %d bytes, %.0f bytes an entry\n", st.entries, bytes, bytes / st.entries)
@knob fx2m.k1 = 0.3
spec = SBendSpec(L=2.0, angle=0.2, k1=@knob_expr(fx2m.k1), k2=0.5, nst=4, integrator_order=4, bend_model=:drift_kick)
O._design_memo_reset!()
for i in 1:6000
    set_knob!("fx2m.k1", 0.3 + 1.0e-6 * i)
    compile_runtime(spec)
    if i in (1000, 4096, 6000)
        s = O._design_memo_stats()
        @printf("scan step %d: %s, %d bytes\n", i, s, Base.summarysize(O._DESIGN_MEMO.table) + Base.summarysize(O._DESIGN_MEMO.order))
    end
end
