# Reviewer R (simplification note review, 2026-12-11; tree 634d7d3). PROBE ONLY.
# The note's PSD seam (section 3, section 9's strong_beam.jl:2345 row): `_validated_covariance`'s
# `minimum(eigvals(Symmetric(cov))) >= -tol` replaced by a Cholesky of `cov + tol I`. Checks:
#  (a) the Cholesky form runs on Float64, Float32, BigFloat and ForwardDiff duals (F-121 runs ForwardDiff through the
#      check; the note leaves it "not verified");
#  (b) it gives the same verdict as the eigenvalue form on today's refusal fixtures' kind of matrices and at the edge
#      (an eigenvalue at -0.5 tol, -0.99 tol, -1.01 tol, -2 tol; an exactly singular covariance; a 6x6 with a zero
#      longitudinal block).
using LinearAlgebra, ForwardDiff, Printf
tol(scale, ::Type{T}) where {T} = T(100) * eps(T) * max(scale, eps(T))
eig_ok(cov::AbstractMatrix{T}) where {T} = minimum(eigvals(Symmetric(cov))) >= -tol(maximum(abs, cov), T)
function chol_ok(cov::AbstractMatrix{T}) where {T}
    t = tol(maximum(abs, cov), T)
    F = cholesky(Symmetric(cov + t * I); check=false)
    return issuccess(F)
end
function with_min_eig(n, lam_rel, ::Type{T}; scale=1.0e-8) where {T}
    # an orthogonal Q, eigenvalues scale * (1, 0.5, ...), the smallest replaced by lam_rel * tol
    Q = Matrix(qr(reshape(sin.(1:(n * n)), n, n)).Q)
    d = [scale * 0.5^(i - 1) for i in 1:n]
    d[end] = 0.0
    A = Q * Diagonal(d) * Q'
    A = (A + A') / 2
    t = Float64(tol(maximum(abs, A), T))
    d[end] = lam_rel * t
    A = Q * Diagonal(d) * Q'
    return Matrix{T}((A + A') / 2)
end
println("== (b) verdicts, eigenvalue form vs Cholesky form ==")
for T in (Float64, Float32), n in (2, 4, 6), lam in (1.0, 0.0, -0.5, -0.99, -1.01, -2.0, -100.0)
    A = with_min_eig(n, lam, T)
    e = eig_ok(A); c = chol_ok(A)
    @printf("%-8s n=%d min eig %+7.2f tol: eigvals %-5s cholesky %-5s %s\n", T, n, lam, e, c, e == c ? "" : "<-- DIFFER")
end
println("== (a) types ==")
setprecision(BigFloat, 256)
A64 = [1.0e-8 2.0e-9 0.0 0.0; 2.0e-9 1.0e-6 0.0 0.0; 0.0 0.0 1.0e-8 0.0; 0.0 0.0 0.0 1.0e-6]
for (name, A) in (("Float64", A64), ("Float32", Float32.(A64)), ("BigFloat", BigFloat.(A64)))
    r = try
        chol_ok(A)
    catch err
        sprint(showerror, err)[1:min(end, 160)]
    end
    println(name, ": cholesky form -> ", r, "; eigvals form -> ", try eig_ok(A) catch err; sprint(showerror, err)[1:min(end, 120)] end)
end
f(p) = begin
    A = copy(A64) .* one(p); A[1, 2] = A[2, 1] = 2.0e-9 * p
    T = typeof(p)
    t = T(100) * eps(Float64) * max(maximum(abs, A), eps(Float64))
    F = cholesky(Symmetric(A + t * I); check=false)
    issuccess(F) ? sum(F.U) : zero(p)
end
r = try
    ForwardDiff.derivative(f, 1.0)
catch err
    "ERROR: " * sprint(showerror, err)[1:min(end, 200)]
end
println("ForwardDiff dual through cholesky(Symmetric(A + tol I); check=false): ", r)
g(p) = begin
    A = copy(A64) .* one(p); A[1, 2] = A[2, 1] = 2.0e-9 * p
    minimum(eigvals(Symmetric(A)))
end
println("ForwardDiff dual through eigvals(Symmetric) (today's path, no extension loaded): ",
        try ForwardDiff.derivative(g, 1.0) catch err; "ERROR: " * sprint(showerror, err)[1:min(end, 160)] end)
println("DONE")
