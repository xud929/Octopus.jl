# On the pre-stage-4 tree. Alternate two numeric geometries in a warm
# host process. No compilation or file I/O inside the measured rebind.
# julia --startup-file=no --threads=4 --project=. survey.jl
using Octopus, Statistics, SHA
const O = Octopus
function point(T,n,L,h)
    observer = MomentObserver(;name="arcs",orders=1)
    girder = BeamLine("G",SBendSpec{T}(L=L,h=h,b0=h), DriftSpec{T}(L=1.);x_offset=1e-4)
    elements = (ThinRFCavitySpec{T}(;harmon=7,strength=0.,gamma0=3.),girder,
        ApertureSpec{T}(;x_limit=0.01,y_limit=0.01),ScheduledObserver(observer),
        GaussianStrongBeamSpec{T}(kbb=1e-10,beta=(1.,1.),sigma=(0.01,0.02),ns=1),
        ThinRFCavitySpec{T}(;frequency=4e8,strength=0.,gamma0=3.),
        ntuple(_ -> DriftSpec{T}(L=1.),n-6)...)
    entries = O._runtime_line_entries(elements)
    beams = O._strong_beams_of(O._physics_line(entries))
    return (;elements,entries,beams,observer,girder)
end
function measure(f,x,y)
    slot = Ref(f(x))
    function run(n)
        t = time_ns()
        for i in 1:n
            slot[] = f(isodd(i) ? x : y)
        end
        return (time_ns()-t)/n
    end
    run(8)
    bytes = minimum((@allocated run(20)) for _ in 1:5)/20
    samples = [run(50) for _ in 1:9]
    return (;ns=median(samples),bytes,samples)
end
function metadata(x)
    return (only(O._aperture_s_positions(x.elements)), O._line_probe_placements(x.elements)[x.observer].s,
        only(O._weak_strong_channels(x.elements,x.beams).attrs).s,
        only(O._strong_strong_collision_arcs((x.elements...,StrongStrongCollision(:ip))))[2])
end
bind(x) = O._bind_line_entries(x.entries,x.elements,nothing)
arc(x) = O._bind_survey(x.entries,x.elements)
frames(x) = O._girder_design_frames(x.girder,Float64(O.total_length(x.girder))/2)
for T in (Float32,Float64), n in (40,130,300)
    a,b = point(T,n,1.,.125),point(T,n,1.5,.25)
    @assert frames(a) != frames(b)
    for x in (a,b)
        ops,info = bind(x)
        line = O._physics_line(ops)
        first_rf, second_rf = line[1],line[5]
        s = x===a ? 2.0 : 2.5
        c = s+n-6
        @assert info.circumference == c && first_rf.ds_turn == T(c-s) && second_rf.ds_turn == T(s)
        @assert first_rf.k === T(2*pi*7*first_rf.beta0/c)
        @assert metadata(x) == (s,s,s,c)
        println("bound ",T," ",n," ",(c,first_rf.k,first_rf.ds_turn,second_rf.ds_turn,metadata(x))," frames ",bytes2hex(sha256(string(frames(x)))))
    end
    for f in (arc,bind,frames,metadata)
        println(T," ",n," ",nameof(f)," ",measure(f,a,b))
        flush(stdout)
    end
end
