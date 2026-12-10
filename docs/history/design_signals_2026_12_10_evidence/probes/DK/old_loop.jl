# The old generic body loop (src/elements/lattice_magnets.jl, `track_particle` of 76e8c4a), copied verbatim, over
# `_body_step` (the curved drift for BEND = :drift_kick) and `_step_kick`.
function old_track(elem::O.LatticeMagnet{M,T,N,ORDER,F,MC,NC,C}, x, px, y, py, z, pz) where {M,T,N,ORDER,F,MC,NC,C}
    x, px, y, py, z, pz = O._entrance(elem, x, px, y, py, z, pz)
    if N == 0 && NC == 0
        elem.L != 0 && ((x, px, y, py, z, pz) = O._body_step(elem, elem.L, x, px, y, py, z, pz))
    elseif elem.L != 0
        hstep = elem.L / elem.nst
        if ORDER == 2
            d = hstep / 2
            for _ in 1:elem.nst
                x, px, y, py, z, pz = O._body_step(elem, d, x, px, y, py, z, pz)
                x, px, y, py, z, pz = O._step_kick(elem, hstep, x, px, y, py, z, pz)
                x, px, y, py, z, pz = O._body_step(elem, d, x, px, y, py, z, pz)
            end
        else
            d1 = T(O._FR_D1) * hstep; d2 = T(O._FR_D2) * hstep
            k1 = T(O._FR_K1) * hstep; k2 = T(O._FR_K2) * hstep
            for _ in 1:elem.nst
                x, px, y, py, z, pz = O._body_step(elem, d1, x, px, y, py, z, pz)
                x, px, y, py, z, pz = O._step_kick(elem, k1, x, px, y, py, z, pz)
                x, px, y, py, z, pz = O._body_step(elem, d2, x, px, y, py, z, pz)
                x, px, y, py, z, pz = O._step_kick(elem, k2, x, px, y, py, z, pz)
                x, px, y, py, z, pz = O._body_step(elem, d2, x, px, y, py, z, pz)
                x, px, y, py, z, pz = O._step_kick(elem, k1, x, px, y, py, z, pz)
                x, px, y, py, z, pz = O._body_step(elem, d1, x, px, y, py, z, pz)
            end
        end
    end
    return O._exit(elem, x, px, y, py, z, pz)
end
