# Run under the archived project 283465aa as described in the audit.
# Test the old eligibility decision with a known zero gap. No physical
# CPU/GPU comparison is inferred from this deliberately identical pair.
include("cases.jl")
println(tsv("precision", "order", "h", "b0", "step", "ratio", "measured", "judged"))
sweep() do r
    op = r.op
    @assert O._dk_design_departure(op, 3) < 0.4
    @assert O._dk_kick_extra_content(op) == 0
    @assert O._dk_design_term(op) < 0.25 && O._dk_step_focusing(op) < 1
    @assert abs(op.h * op.L) < 1
    class = O._cross_backend_rounding(op)
    beam = O._contract_default_initial_rep(400, r.T)
    same = O._cross_backend_agreement(beam, beam)
    j = O._cross_backend_judgement(class, same; turns=3, beam, rng=O._cross_backend_point_rng())
    @assert isempty(j.violations) && j.judged == class.measured
    @assert j.judged || occursin("outside the measured regime", j.note)
    @assert j.judged == (r.step < 0 || (r.step == 0 && r.T === Float64))
    println(tsv(key(r)..., Float64(O._dk_dipole_mismatch(op)), class.measured, j.judged))
end
