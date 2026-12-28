# Precision/remainder check for the near-round residual. Run from Octopus
# via julia --project=. -t1 moments.jl. The independent positive-series
# oracle follows by expanding e^(q(1-z)) after factoring out e^(-q).
using Octopus, Printf
const O = Octopus

function positive_moment(q,j)
    term = inv(BigFloat(j+1))
    s = term
    for k in 1:1500
        term *= q/(j+1+k)
        s += term
        if k>q && term<eps(BigFloat)*s/16
            # Bound omitted terms by the next one times a geometric tail.
            r = q/(j+2+k)
            @assert term*r/(1-r)<eps(BigFloat)*s
            return exp(-q)*s
        end
    end
    error("positive expansion did not converge")
end

function taylor(q,j,n)
    t=one(q)
    s=zero(q)
    for k in 0:n-1
        s += t/(j+k+1)
        t *= -q/(k+1)
    end
    s
end

# Direct expansion of the integrand of the potential. Write
# density/exp(−qz) = exp(Σ a_k(z) η^k) = Σ b_n(z) η^n.
# Then n b_n = Σ k a_k b_(n-k). Coefficients stored by degree + 1.
function coefficients(q,d)
    p = [BigFloat[1]]
    for n in 1:6
        r = zeros(BigFloat,2n+1)
        for k in 1:n, (i,c) in enumerate(p[n-k+1])
            iseven(k) && (r[i+k] += c)
            r[i+k+1] += c*k*(isodd(k) ? d : -q)
        end
        push!(p,r./n)
    end
    p[5:7]
end
integrate(p,m) = sum(p[i]*m[i-2] for i in 5:length(p))

function verify(bits)
    setprecision(BigFloat,bits) do
        inner,outer = O._near_round_eta_bounds(zero(BigFloat))
        worst_short=worst_long=worst_actual=worst_above=worst_term=zero(BigFloat)
        chainmax=chainbound=zero(BigFloat)
        us = zeros(BigFloat,3)
        for q in BigFloat[0,1e-12,.125,1,1.999,2,nextfloat(BigFloat(2)),4,8,32,100]
            got = O._near_round_moments_3_11(q)
            exact = setprecision(BigFloat,1024) do
                Dict(j=>positive_moment(BigFloat(q),j) for j in 3:11)
            end
            for j in 3:11
                a = got[j-2]
                diff = abs(a-exact[j])
                if q>2
                    worst_above = max(worst_above,diff)
                    continue
                end
                worst_actual = max(worst_actual,diff)
                setprecision(BigFloat,1024) do
                    z=BigFloat(q)
                    short = abs(taylor(z,j,25)-exact[j])
                    long = abs(taylor(z,j,200)-exact[j])
                    term = z^25/factorial(big(25))/(j+26)
                    @assert short<=term+128eps(BigFloat)
                    @assert long<2.0^-700
                    worst_short=max(worst_short,short)
                    worst_long=max(worst_long,long)
                    worst_term=max(worst_term,term)
                end
            end
            q>2 && continue
            # Read the deviation in the actual consumer using its own q,d
            # from rounded coordinates. Compare with the independent expansion.
            for θ in (0.,.31,.78,1.27,pi/2)
                x,y = sqrt(2q)*cos(BigFloat(θ)),sqrt(2q)*sin(BigFloat(θ))
                qq=(x*x+y*y)/2
                qq>2 && continue
                d=(x*x-y*y)/2
                U, Uabs = setprecision(BigFloat,1024) do
                    m = Dict(j=>positive_moment(BigFloat(qq),j) for j in 3:11)
                    p = coefficients(BigFloat(qq),BigFloat(d))
                    integrate.(p,Ref(m)),sum.(abs,p)
                end
                us .= max.(us,Uabs)
                for k in 1:9
                    e = inner+(outer-inner)*k/10
                    _,dw=O._near_round_blend(e)
                    value=O._near_round_potential_residual(one(e),e,x,y)
                    target=setprecision(BigFloat,1024) do
                        sum(U[m]*BigFloat(e)^(m+3) for m in 1:3)
                    end
                    chainmax=max(chainmax,abs(value-target)*dw)
                end
            end
        end
        # For |d|<=q<=2 the coefficient 1-norms of U4:U6 are bounded by
        # (16,26,42) by triangle inequality term by term in theory §7.1.
        @assert all(us .<= (16,26,42))
        chainbound = worst_term*(16 + 26outer + 42outer^2)*outer^3*BigFloat(3.75)
        @assert chainmax <= chainbound
        @printf("%d,%.9e,%.9e,%.9e,%.9e,%.9e,%.9e,%.9e,%.9e,%.9e\n",bits,
            worst_short,worst_term,worst_long,worst_actual,worst_above,outer,
            chainmax,chainbound,chainmax/eps(BigFloat))
    end
end

println("bits,M25_abs,M25_bound,M200_abs,actual_q_le_2,actual_q_gt_2,outer_eta,dw_dU_abs,dw_dU_M25_bound,dw_dU_in_eps")
foreach(verify,(256,512))
