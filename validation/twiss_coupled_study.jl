#=
Coupled 6D assignment, continuation and joint ambiguity study.
Run: julia --project=. validation/twiss_coupled_study.jl
Then: python validation/plot_twiss_coupled.py
Inputs: deterministic manufactured symplectic maps and a matched eight-cell
double-bend achromat ring. No environment overrides or external executables.
Outputs: tab-separated input maps, scores, scans and provenance in
result/twiss_coupled/. All angles are radians per turn. See theory 10.4,
13.6 and the joint readout below 13.6. Assert analytic projector and
basis identities to 1e-11 in dimensionless test coordinates. The ring
uses a 1e-10 Frobenius symplecticity limit on its composed map. Threshold
classification uses Octopus's own reported uncertainty and chord policy.
=#
if !isdefined(@__MODULE__, :Octopus)
    include(joinpath(@__DIR__, "..", "src", "Octopus.jl"))
end
using .Octopus
using LinearAlgebra, Random, SHA

const OUT = joinpath(@__DIR__, "..", "result", "twiss_coupled")
const S = Octopus._symplectic_form(6)
const PERMS = Octopus._MODE_PERMUTATIONS
const TOL = 1e-11
const GLOBAL = TwissDispersionAnalysis(mode_assignment=:global_signed_area, scaling=:none,
                                      dispersion_routes=(:eigenplane,), symplectic_rtol=1e-10)
const MAPS = Dict{String,Matrix{Float64}}()

function record(id, M)
    @assert !haskey(MAPS, id)
    MAPS[id] = M
    return M
end

function table(name, rows)
    @assert !isempty(rows)
    open(joinpath(OUT, name * ".tsv"), "w") do io
        println(io, join(keys(first(rows)), '\t'))
        for row in rows
            @assert keys(row) == keys(first(rows))
            println(io, join(values(row), '\t'))
        end
    end
    println(name, " rows ", length(rows))
end

function mix(i, j, theta)
    U = Matrix(1.0I,3,3)
    U[[i,j],[i,j]] = Octopus._rotation2(-theta)
    return kron(U, I(2))
end

function manufactured(W, tunes)
    R = cat(Octopus._rotation2.(tunes)...; dims=(1,2))
    return W * R * Octopus._symplectic_inverse(W)
end

modes(r) = [m for c in r.clusters.clusters if c.resolved for m in determined_value(c.modes)]
outer(u) = -imag(u*u')*S
code(p) = join(p)
score(A,p) = sum(A[i,p[i]] for i in 1:3)

# For distinct roots tau, Glukhov's unnormalized cofactors c_ij are
# K_ij prod_{k!=j}(tau_j-tau_k). Check the independent cofactor formula
# in Parameterization_v1.py, revision 7083d4c5c81d1d18e41715fa16a570bfa2e1d4e0.
function compare!(rows, id, M, x)
    r = analyze(GLOBAL, record(id,M))
    lb = determined_value(r.dispersion.labels)
    K = transpose(lb.signed_areas)
    tau = [2cos(m.tune) for m in modes(r)]
    w = [prod(tau[j]-tau[k] for k in 1:3 if k != j) for j in 1:3]
    Z = M + Octopus._symplectic_inverse(M)
    C = zeros(3,3)
    for i in 1:3
        a,b = filter(!=(i),1:3)
        ab = Z[2a-1:2a,2b-1:2b]
        C[i,:] = (Z[2a,2a] .- tau) .* (Z[2b,2b] .- tau) .- det(ab)
    end
    @assert norm(C - K*Diagonal(w)) < TOL
    # The normalized absolute score uses abs(c_ij / sum_i c_ij).
    policies = (signed=K, absolute=abs.(K), weighted=abs.(C))
    seq = analyze(TwissDispersionAnalysis(scaling=:none, dispersion_routes=(:eigenplane,)), M)
    sl = determined_value(seq.dispersion.labels)
    sequential = (sl.transverse..., sl.longitudinal)
    wins = map(A -> PERMS[argmax([score(A,p) for p in PERMS])], policies)
    @assert wins.signed == lb.assignment.winner
    for p in PERMS
        push!(rows, (;id, control=x, permutation=code(p), sequential=code(sequential),
            signed=score(K,p), absolute=score(abs.(K),p), weighted=score(abs.(C),p),
            best_signed=code(wins.signed), best_absolute=code(wins.absolute),
            best_weighted=code(wins.weighted), min_area=minimum(K)))
    end
    return wins
end

function comparisons()
    rows = NamedTuple[]
    axis = [0. -1 1; 1 0 -1; -1 1 0]/sqrt(3)
    W = kron(exp(1.12axis), I(2))
    compare!(rows, "cycle", manufactured(W,(0.37,0.81,1.27)),1.12)
    identity_score = only(row.signed for row in rows if row.permutation=="123")
    @assert all(row.signed < identity_score for row in rows if count(i -> row.permutation[i] == "123"[i], 1:3)==1)
    @assert maximum(row.signed for row in rows) > identity_score
    @assert all(count(i -> row.best_signed[i] == "123"[i], 1:3) == 0 for row in rows)
    # Symplectic two-mode squeeze, det of the off-diagonal blocks < 0.
    squeeze = Matrix(1.0I,6,6)
    Z = Diagonal([1.,-1.])
    squeeze[1:4,1:4] = [cosh(0.8)*I(2) sinh(0.8)*Z; sinh(0.8)*Z cosh(0.8)*I(2)]
    compare!(rows, "negative", manufactured(squeeze,(0.37,0.81,1.27)),0.8)
    @assert last(rows).min_area < -0.5
    fixed = mix(1,2,1.1) * mix(1,3,-0.7) * mix(2,3,0.8)
    scan = [compare!(rows, "fixed_$i", manufactured(fixed,(0.37,t,1.27)),t)
            for (i,t) in enumerate(range(0.45,1.18; length=31))]
    @assert length(unique(p.signed for p in scan)) == 1
    @assert length(unique(p.weighted for p in scan)) > 1
    table("assignments", rows)
end

function thresholds()
    rows = NamedTuple[]
    for a in (1., 4., 16.), unc in (0., 1e-12, 1e-9), scaling in (:none, :auto, (1/a,1.,1.))
        W = Diagonal([a,1/a,1.,1.,1.,1.])*mix(1,3,0.3)
        for gap in [0.; [k*10.0^e for e in -16:-4 for k in (1.,2.,5.)]]
            id = "split_$(length(rows)+1)"
            M = record(id, manufactured(W,(0.73+gap,1.41,0.73)))
            analysis = TwissDispersionAnalysis(; scaling, map_uncertainty=unc,
                dispersion_routes=(:eigenplane,), mode_assignment=:global_signed_area, strict=false)
            r = analyze(analysis,M)
            @assert r.status !== :failed (a,unc,scaling,gap,r.failures)
            c = r.clusters.clusters[r.dispersion.longitudinal_cluster]
            @assert length(c.half_members) <= 2
            kind = if is_ambiguous(r.physical.eta)
                @assert !is_determined(r.dispersion.labels)
                reported = ambiguity_set(r.physical.eta).kind
                @assert reported == (c.internal_gap <= Octopus._EXACT_SET_MULTIPLIER*c.rho_M1 ?
                                     :exact_set : :orientation_envelope)
                reported
            else
                @assert c.resolved && is_determined(r.physical.eta)
                :resolved
            end
            push!(rows, (;id, stretch=a, scaling=string(scaling), uncertainty=unc,
                gap, measured=minimum(abs(r.clusters.eigenvalues[i]-r.clusters.eigenvalues[j])
                    for i in 1:5 for j in i+1:6), rho=c.rho_M1, kappa=determined_value(c.kappa_frame), kind))
        end
    end
    @assert Set(r.kind for r in rows) == Set([:resolved,:exact_set,:orientation_envelope])
    table("thresholds",rows)
end

function limits_by_path()
    rows = NamedTuple[]
    W0 = Matrix(1.0I,6,6)
    limit = record("endpoint",manufactured(W0,(0.73,1.41,0.73)))
    for theta in (-0.3,0.3), gap in (1e-3,1e-6,1e-8)
        id = "path_$(length(rows)+1)"
        W = mix(1,3,theta)
        M = record(id,manufactured(W,(0.73+gap,1.41,0.73)))
        r = analyze(GLOBAL,M)
        lb = determined_value(r.dispersion.labels)
        eta_px = determined_value(r.physical.eta)[2]
        err = abs(eta_px + cos(theta)*sin(theta))
        @assert lb.assignment.score_gap > 1.6 && lb.longitudinal_margin > 0.8
        @assert norm(M-limit) < 2gap && err*gap < 1e-12
        push!(rows,(;id,theta,gap,distance=norm(M-limit),eta_px,err,
            z_margin=lb.longitudinal_margin,score_gap=lb.assignment.score_gap))
    end
    table("paths",rows)

    # Pure transverse group: rank zero for the group, unique dispersion
    # of the isolated z mode. The triple case includes both the origin
    # and a unit-radius boundary in every direction after whitening.
    transverse = analyze(GLOBAL,record("transverse",manufactured(W0,(0.73,0.73,1.41))))
    c = only(filter(c -> !c.resolved,transverse.clusters.clusters))
    set = Octopus._dispersion_ambiguity_set(c)
    @assert norm(set.shape) < TOL && norm(determined_value(transverse.physical.eta)) < TOL
    triple = analyze(GLOBAL,record("triple",manufactured(W0,(0.73,0.73,0.73))))
    ball = ambiguity_set(triple.physical.eta)
    @assert norm(ball.shape-I/4) < TOL && norm(ball.center) < TOL
    # For a unit transverse direction d, choose u_z real, with
    # Im(u_r) = -sqrt(1-u_z^2) d. This realizes every radius up to 1/2.
    samples = NamedTuple[]
    for d in eachcol(Matrix(1.0I,4,4)), radius in (0.,0.125,0.25,0.375,0.5)
        t = sqrt((1+sqrt(1-4radius^2))/2)
        c1 = (d[2]-im*d[1])*sqrt(1-t^2)
        c2 = (d[4]-im*d[3])*sqrt(1-t^2)
        P = outer(ComplexF64[c1,-im*c1,c2,-im*c2,t,-im*t])
        err = norm(P[1:4,6] - radius*d)
        @assert err < TOL
        push!(samples,(;axis=argmax(d),radius,h=P[5,5],err))
    end
    table("triple",samples)
end

function ring_base()
    # Each block is linearized at the same on-axis fixed point. Close
    # eight identical double bends with RF at the achromatic boundary.
    block(elem) = one_turn_matrix((compile_runtime(elem),)).matrix
    drift(l) = block(DriftSpec(L=l))
    quad(k) = block(ThinQuadrupoleSpec(k1l=k))
    skew(k) = block(ThinQuadrupoleSpec(k1sl=k))
    B = block(SBendSpec(L=1., h=pi/8, b0=pi/8, nst=8, integrator_order=4))
    H = drift(1.) * B
    kc = 2H[2,6] / H[1,6]
    arc = B * drift(1.) * quad(kc) * H
    @assert norm(arc[1:4,6]) < 1e-12
    A, C, E = drift.((0.35, 0.9, 0.45))
    F, G, J = quad.((0.46, -0.78, 0.11))
    cell = J * E * F * C * G * A * arc * A * G * C * F * E * J
    @assert norm((cell^8)[1:4,6]) < 1e-11
    ring = skew(-0.001) * cell^5 * skew(0.001) * cell^3
    # 72 harmonics at the 59.2 m circumference. A bare element's RF
    # map omits velocity slip. Include the linear slip explicitly.
    gamma = 6000.
    circ = 8 * (4 + 2 * (0.35 + 0.9 + 0.45))
    f = 72 * 299792458.0 * sqrt(1-gamma^-2) / circ
    slip = Matrix(1.0I,6,6)
    slip[5,6] = circ/gamma^2
    crab = block(ThinCrabCavitySpec{1}(f; strengthX=(-0.001,)))
    rf = block(ThinRFCavitySpec(f; strength=1., gamma0=gamma)) - I
    return (arc=arc, kc=kc, ring=slip * crab * ring, rf=rf, frequency=f)
end

# F8 overlap, same observation point and same canonical units throughout.
# One slot per dimension of each group. The overlap with a group is
# invariant under independent unitary changes of either frame. Equal
# slots carry no individual identity. Keep the previous membership when
# merging, then flag the unresolved permutations on exit.
function follow(previous, frames)
    slots = [i for (i,V) in enumerate(frames) for _ in axes(V,2)]
    @assert length(slots) == 3
    overlaps = [norm(A' * S * B) / (2sqrt(size(A,2))) for A in previous, B in frames]
    orders = unique([ntuple(i -> slots[p[i]],3) for p in PERMS])
    ranked = sort(orders; by=p -> -score(overlaps,p))
    gap = length(ranked) > 1 ? score(overlaps,ranked[1])-score(overlaps,ranked[2]) : missing
    order = first(ranked)
    return (frames=[frames[i] for i in order], order=order, gap=gap,
            ambiguous=!ismissing(gap) && gap <= TOL)
end

function passage()
    rows = NamedTuple[]
    initial = reshape(ComplexF64[1,-im],2,1)
    previous = [kron(Matrix(1.0I,3,3)[:,j:j],initial) for j in 1:3]
    identified = true
    for (i,delta) in enumerate((-0.01,-1e-5,-1e-13,0.,1e-13,1e-5,0.01))
        W = mix(2,3,0.02i)*mix(1,3,0.1i)
        M = record("passage_$i", manufactured(W,(0.73+delta,1.41,0.73)))
        r = analyze(GLOBAL,M)
        frames = [determined_value(c.frame) for c in r.clusters.clusters]
        match = follow(previous,frames)
        group = size(match.frames[3],2)
        @assert group == (abs(delta) <= 1e-13 ? 2 : 1)
        identified &= group == 1 && !match.ambiguous
        # The plane chosen on exit cannot be recovered from the group
        # alone. Continue the group projector through the split instead.
        @assert match.ambiguous == (i >= 6)
        V = group == 2 ? match.frames[3] : hcat(match.frames[1],match.frames[3])
        A = hcat(real(V), -imag(V))
        P = A * ((A'*S*A) \ (A'*S))
        err = norm(P - W[:,[1,2,5,6]]*W[:,[1,2,5,6]]')
        @assert err < TOL
        push!(rows,(;id="passage_$i", delta, group, gap=match.gap,
            ambiguous_exit=match.ambiguous, projector_error=err, individual_known=identified))
        previous = group == 1 && !identified ? [V,match.frames[2],V] : match.frames
    end
    table("passage",rows)
end

function ring_scan()
    base = ring_base()
    rows = NamedTuple[]
    previous = Matrix{ComplexF64}[]
    # Independently inspect the graph route when continuation and local
    # assignment differ. Record every failed downstream reconstruction.
    diagnostics = NamedTuple[]
    for (i,strength) in enumerate(range(0.33,0.39; length=241))
        id = "ring_$i"
        M = record(id, (I+strength*base.rf)*base.ring)
        r = analyze(GLOBAL,M)
        lb = determined_value(r.dispersion.labels)
        assignment = lb.assignment
        ms = modes(r)
        frames = [reshape(m.vector,6,1) for m in ms]
        match = isempty(previous) ? (order=assignment.winner, gap=missing, ambiguous=false,
                                    frames=frames[collect(assignment.winner)]) : follow(previous,frames)
        @assert !match.ambiguous
        previous = match.frames
        tracked = ms[match.order[3]]
        # Compare the continued plane directly in the common frame. Its
        # projector survives even where graph factorization is ill-conditioned.
        P = outer(tracked.vector)
        Ulong = hcat(real(tracked.vector[5:6]), -imag(tracked.vector[5:6]))
        local_sel = determined_value(r.diagnostics.longitudinal_selection)
        if match.order[3] == lb.longitudinal
            @assert norm(determined_value(r.physical.eta)-P[1:4,6]) < TOL
        end
        if match.order[3] != lb.longitudinal
            rc = analyze(TwissDispersionAnalysis(mode_assignment=:global_signed_area, scaling=:none,
                symplectic_rtol=1e-10, longitudinal_mode=tracked.index, dispersion_routes=(:eigenplane,), strict=false), M)
            @assert rc.dispersion.longitudinal == tracked.index
            err = norm(determined_value(rc.physical.eta)-P[1:4,6])
            @assert err < TOL
            push!(diagnostics,(;id, strength, status=rc.status, eta_error=err, failures=isempty(rc.failures) ? "none" : join(rc.failures," | ")))
        end
        tunes = [m.tune for m in ms]
        separation = minimum(abs(angle(cis(tunes[a]-tunes[b]))) for a in 1:2 for b in a+1:3)
        push!(rows, (;id, strength, separation, local_order=code(assignment.winner), continued=code(match.order),
            local_tune=tunes[lb.longitudinal], tracked_tune=tracked.tune,
            z_margin=lb.longitudinal_margin, score_gap=assignment.score_gap, overlap_gap=match.gap,
            sigma_min=minimum(local_sel.projection_singular_values),
            tracked_sigma_min=minimum(svdvals(Ulong)),
            condition=determined_value(local_sel.projection_condition),
            tracked_condition=cond(Ulong),
            eta_x=determined_value(r.physical.eta)[1], tracked_eta_x=P[1,6],
            h=determined_value(r.physical.h), tracked_h=P[5,5]))
    end
    @assert first(rows).h > 0.99 && last(rows).tracked_h < 0.01
    @assert first(rows).local_order == first(rows).continued && last(rows).local_order != last(rows).continued
    table("ring",rows)
    table("continued_checks",diagnostics)
    @assert all(row -> row.status === :passed, diagnostics)
    println("ring central k1l ", base.kc, ", RF frequency ", base.frequency)
end

# The three Pauli coordinates belong to ONE rank-one selector. The two
# dispersion readouts cannot be scanned over independent unit spheres.
function joint(U, C)
    P = -imag.(U*C*U')*S
    return [P[1:4,6]; P[1:4,5]; P[5,5]]
end

const PAULI = ([0 1;1 0], [0 -im; im 0], [1 0;0 -1])
affine(U) = (joint(U, I(2)/2), hcat((joint(U,B/2) for B in PAULI)...))

function joint_study()
    rows = NamedTuple[]
    rng = MersenneTwister(20261225)
    W0 = Matrix(1.0I,6,6)
    W1 = mix(2,3,0.4)
    W2 = Octopus._identity_contract_mcal([0.2,0.1,0.,0.], [0.,0.3,0.1,0.]) * W1
    for (i,W) in enumerate((W0,W1,W2))
        id = "joint_$i"
        M = record(id, manufactured(W,(0.73,1.41,0.73)))
        r = analyze(GLOBAL,M)
        set = ambiguity_set(r.physical.eta)
        @assert set.kind === :exact_set
        U = W[:,[1,5]] - im * W[:,[2,6]]
        mid, F = affine(U)
        @assert norm(set.center - mid[1:4]) < TOL
        @assert norm(set.shape - F[1:4,:]*F[1:4,:]') < TOL
        # Compare the affine sphere with a plane constructed in real
        # coordinates, then change the cluster basis by a random unitary.
        worst = 0.
        for _ in 1:128
            c = normalize(randn(rng,ComplexF64,2))
            V = Matrix(qr(randn(rng,ComplexF64,2,2)).Q)
            u = U*c
            n = [real(dot(c,B*c)) for B in PAULI]
            @assert abs(norm(n)-1) < TOL
            A = hcat(real(u),-imag(u))
            P = A * ((A'*S*A) \ (A'*S))
            v = [P[1:4,6]; P[1:4,5]; P[5,5]]
            m2, F2 = affine(U*V)
            worst = max(worst, norm(M*P-P*M), norm(v-mid-F*n), norm(m2-mid),
                norm(F2*F2'-F*F'), norm(v-joint(U*V,V'*c*c'*V)))
            if abs(v[9]) > sqrt(eps()) && minimum(svdvals(A[5:6,:])) > sqrt(eps())
                graph = A[1:4,:]/A[5:6,:]
                worst = max(worst, norm(v[5:8]/v[9]-graph[:,1]), norm(v[1:4]-v[9]*graph[:,2]))
            end
            d = normalize(randn(rng,9))
            # Support endpoints are the extremal eigenvalues of the
            # Hermitian readout. Recover the matrix by polarization.
            f(z) = dot(d,joint(U,z*z'))
            a,b = ComplexF64[1,0],ComplexF64[0,1]
            off = (f(a+b)-f(a-b)-im*(f(a+im*b)-f(a-im*b)))/4
            bounds = eigvals(Hermitian([f(a) off; conj(off) f(b)]))
            worst = max(worst,norm(bounds .- dot(d,mid) - [-1,1]*norm(F'*d)))
        end
        @assert worst < TOL
        push!(rows,(;id, samples=128, joint_rank=rank(F;atol=TOL), eta_rank=rank(F[1:4,:];atol=TOL),
            h_min=mid[9]-norm(F[9,:]), h_max=mid[9]+norm(F[9,:]), worst))
    end
    table("joint",rows)
    # At the north pole h vanishes. The projector stays finite and the
    # graph slope has no finite limit. Never divide in the excluded cap.
    U = W0[:,[1,5]] - im * W0[:,[2,6]]
    limits = map((1e-1,1e-2,1e-3,1e-4,1e-6,0.)) do t
        c = [sqrt(1-t^2), t]
        v = joint(U,c*c')
        @assert abs(v[9]-t^2) < TOL && abs(v[5]-t*c[1]) < TOL
        zeta = v[9] > sqrt(eps()) ? v[5]/v[9] : missing
        (;t, h=v[9], eta_px=v[2], h_zeta_x=v[5], zeta_x=zeta)
    end
    table("limits",limits)
end

function main()
    mkpath(OUT)
    comparisons()
    passage()
    ring_scan()
    thresholds()
    limits_by_path()
    joint_study()
    table("maps",[(;id, entries_column_major=join(vec(MAPS[id]),",")) for id in sort(collect(keys(MAPS)))])
    root = dirname(@__DIR__)
    open(joinpath(OUT,"provenance.txt"),"w") do io
        println(io,"base revision (source hashes below identify local edits) ",readchomp(`git -C $root rev-parse HEAD`))
        println(io,"Julia ",VERSION," ",Sys.CPU_NAME," BLAS ",BLAS.get_config())
        println(io,"coordinates x px y py z pz, phases rad/turn, lambda=exp(-i mu), one point after RF")
        println(io,"eigenplane route, scaling none except thresholds, global signed unless noted")
        println(io,"chord ",GLOBAL.resolution_chord," exact multiplier ",Octopus._EXACT_SET_MULTIPLIER,
                " symplectic rtol ",GLOBAL.symplectic_rtol," comparison atol ",TOL," joint division floor ",sqrt(eps()))
        println(io,"assignment tie multiplier ",Octopus._LABEL_TIE_MULTIPLIER,
                " overlap tolerance ",TOL," path error limit 1e-12/gap")
        files = readlines(`git -C $root ls-files src Manifest.toml Project.toml`)
        for file in [(@__FILE__), joinpath(@__DIR__,"plot_twiss_coupled.py"), joinpath.(root,files)...]
            (endswith(file,".jl") || endswith(file,".toml") || endswith(file,".py")) || continue
            println(io,relpath(file,root)," ",bytes2hex(sha256(read(file))))
        end
    end
    println("Coupled optics study passed.")
end
abspath(PROGRAM_FILE) == (@__FILE__) && main()
