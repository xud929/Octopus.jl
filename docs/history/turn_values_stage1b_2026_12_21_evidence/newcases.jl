# Construction inputs, independent of the turn realisers and their method table.
# Give different values to neighbours so that a swapped pair cannot pass.
function _tv_more_cases(replay, T)
    O = Octopus
    for S in registered_element_specs()
        meta = element_meta(S)
        ctor = meta.friendly_constructor
        k = meta.kind
        thick = meta.runtime_type === O.LatticeMagnet
        thin = meta.runtime_type === O.ThinMultipole
        if thick
            replay(q -> ctor(; numeric_type=T, L=0.2, b0=q, kn=(0.,2q), ks=(3q,4q),
                  wedge_coeff=(5q,6q), e1=7q, e2=8q, hface1=9q, hface2=10q,
                  fint1=11q, fint2=12q, hgap1=13q, hgap2=14q, va=15q, vs=16q,
                  fringe=:all, bend_fringe=true))
        elseif thin
            if haskey(meta.parameters, :knl)
                replay(q -> ctor(; numeric_type=T, knl=(q,2q),ksl=(3q,4q)))
            else
                kicks = filter(in((:hkick,:vkick)),keys(meta.parameters))
                replay(q -> ctor(; numeric_type=T, (key => (key === :hkick ? q : -q) for key in kicks)...))
            end
        end
        if haskey(O._FOLDED_NAMED_STRENGTHS,k)
            aliases = O._FOLDED_NAMED_STRENGTHS[k]
            isempty(aliases) && continue
            lengths = thin ? (;) : (; L=0.2)
            fields = Tuple(sym for (n,s,i) in aliases for sym in (n,s))
            replay(q -> ctor(;numeric_type=T, lengths...,
                       (key => j*q for (j,key) in enumerate(fields))...),fields)
        end
    end
    replay(q -> SolenoidSpec{T}(;L=0.2, ks=q, kn=(2q,3q), kskew=(4q,5q)))
    replay(q -> CorrectorSpec{T}(;L=0.2, hkick=q, vkick=-q, nst=3, integrator_order=4))
    replay(q -> ApertureSpec{T}(; shape=:ellipse, x_limit=q, y_limit=2q, dx=-q, dy=-2q))
    replay(q -> PatchSpec{T}(; angle_y=0.01, t_offset=q))
    replay(q -> LorentzBoostSpec{T}(q))
    replay(q -> RevLorentzBoostSpec{T}(q))
    replay(q -> CrabDispersionSpec{T}(;zeta1=q,zeta2=2q,zeta3=3q,zeta4=4q))
    replay(q -> MomentumDispersionSpec{T}(;eta1=q,eta2=2q,eta3=3q,eta4=4q))
    replay(q -> XYCouplingSpec{T}(;r1=q,r2=2q,r3=3q,r4=4q))
    replay(q -> ChromaticityKickSpec{T}(;xi=(q,-q),beta=(1+q,2+q),alpha=(2q,3q),
        zeta=(4q,5q,6q,7q),eta=(8q,9q,10q,11q),R=(12q,13q,14q,15q)))
    replay(q -> LumpedRadSpec{T}(;damping_turns=(100+q,200+q,300+q),beta=(1+q,2+q,3+q),
        alpha=(q,2q,3q),emit=(4q,5q,6q),zeta=(7q,8q,9q,10q),eta=(11q,12q,13q,14q),
        R=(15q,16q,17q,18q),rng_id=61027))
    replay(q -> ThinAcceleratingCavitySpec{T}(4e8*(1+q); gamma0=3+q, strength=q, phase=2q))
    replay(q -> ThinAcceleratingCavitySpec{T}(4e8; voltage=1e6*q, charge=1+q,
                                              mc2=1e8*(1+2q), e0=2e9*(1+3q)))
end
