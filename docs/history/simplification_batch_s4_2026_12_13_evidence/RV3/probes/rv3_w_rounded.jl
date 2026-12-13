# rv3_w_rounded.jl (reviewer RV3, 2026-12-13): the host's Float64 w(z) replaced by the 256-bit w correctly rounded to
# Float64 (an `@eval` of `faddeeva_w_approx_reim(::Float64, ::Float64)`, the host kick's route through `faddeeva_w`;
# this process only; the device kernels call `faddeeva_w_upper_reim` and are untouched). Included as a prelude.
@eval Octopus @inline function faddeeva_w_approx_reim(zr::Float64, zi::Float64)
    w = setprecision(BigFloat, 256) do
        faddeeva_w(Complex{BigFloat}(BigFloat(zr), BigFloat(zi)))
    end
    return Float64(real(w)), Float64(imag(w))
end
