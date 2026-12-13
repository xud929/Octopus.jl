# rv4_plant_delta_order.jl (reviewer RV4, 2026-12-13): a planted defect for unit F's `_misalign_matrix_delta`, this
# process only (OCTOPUS_EXTRACT_PRELUDE of test/run_extracted_testsets.jl, or an include at top level): the :bmad delta
# composed in MAD-X's order (R_z R_x R_y) while `_misalign_matrix`'s W (the frames' axes) keeps Bmad's (R_y R_x R_z).
# With a roll and a pitch the offsets then disagree with the axes at first order in the roll times the pitch (the body's
# face displaced sideways by about (L/2) sin(tilt) sin(y_pitch)); a test whose reference is the tree's own frames in
# 256 bits shares the defect and cannot see it.
@eval Octopus function _misalign_matrix_delta(::Type{T}, θ, φ, ψ, madx::Bool) where {T}
    sv(a) = (a = T(a); (sin(a), 2 * sin(a / 2)^2))
    (sθ, vθ), (sφ, vφ), (sψ, vψ) = sv(θ), sv(φ), sv(ψ)
    n = zero(T)
    Ey = (-vθ, n, sθ, n, n, n, -sθ, n, -vθ)
    Ex = (n, n, n, n, -vφ, sφ, n, -sφ, -vφ)
    Ez = (-vψ, -sψ, n, sψ, -vψ, n, n, n, n)
    return _m3d(_m3d(Ez, Ex), Ey)                 # PLANTED: MAD-X's order for both conventions
end
println("planted: _misalign_matrix_delta composes MAD-X's order for :bmad too (rv4_plant_delta_order.jl)")
