using Octopus, Test
const O=Octopus
@show O._ThinTurnSpecs O._LatticeTurnSpecs
function allocation(f,base)
    f(base,nothing)
    minimum(@allocated(f(base,nothing)) for _ in 1:4)
end
function check(T,make,name)
    v = TurnValue([0.,0.11,-0.07];nominal=0.11,name="x")
    spec = make(v)
    println((T,name,kind(spec))); flush(stdout)
    base = compile_runtime(spec).base
    row = O._TurnRow()
    f = O._turn_realiser(row,spec,base,nothing,nothing)
    O._check_turn_readers(spec,row.readers,"x")
    @test isbits(base)
    @test O._turn_numeric(base) === compile_runtime(make(0.11))
    for n in 0:2
        O._fill_turn_row!(row,n)
        got = f(base,nothing)
        num = compile_runtime(make(turn_value(v,n)))
        @test O._turn_numeric(got) === num
        @test typeof(got) === typeof(base)
        q = T.((.001, .001, .002, .002, .003, .003))
        @test got(q...) === num(q...)
        @test got(TrackingContext(),1,q...) === num(q...)
        println("n=",n," bytes=",allocation(f,base)," size=",sizeof(got));flush(stdout)
    end
end
for T in (Float32,Float64)
    for (name,make) in (
        :thin=> q -> ThinQuadrupoleSpec{T}(; k1l=q),
        :kicker=> q -> KickerSpec{T}(; hkick=q, vkick=-q),
        :solenoid=> q -> SolenoidSpec{T}(; h=0.18, L=1., ks=q, kn=(0.,q)),
        :solenoid2=> q -> SolenoidSpec{T}(; h=0.18, L=1., ks=q, kn=(.11,q)),
        :solenoid3=> q -> SolenoidSpec{T}(; h=0.18, L=1., ks=q),
        :quad=> q -> QuadrupoleSpec{T}(; L=1.,k1=q),
        :face=> q -> QuadrupoleSpec{T}(; L=1.,k1=0.15,e1=q),
        :dipole=> q -> SBendSpec{T}(; h=0.11, L=1., b0=q, nst=3, integrator_order=4),
        :kick=> q -> SBendSpec{T}(; h=0.11, L=1., b0=q, bend_model=:drift_kick, nst=3, integrator_order=4),
        :dkq=> q -> SBendSpec{T}(; h=0.11, L=1., b0=.11, k1=q, bend_model=:drift_kick, nst=3, integrator_order=4),
        :combined=> q -> SBendSpec{T}(; h=0.11, L=1., b0=q, kn=(0.11,q), e1=q, hface2=q, fint1=q,hgap1=0.01, bend_fringe_model=:sad, nst=3),
        :exactq=> q -> SBendSpec{T}(; h=0.11, L=1., b0=.11, k1=q, nst=3, integrator_order=4),
        :exactq2=> q -> SBendSpec{T}(; h=0.11, L=1., b0=.11, k1=q, nst=3),
        :sept=> q -> QuadrupoleSpec{T}(; h=0.11, L=1., k1=q, nst=3)
    )
        check(T, make, name)
    end
end
