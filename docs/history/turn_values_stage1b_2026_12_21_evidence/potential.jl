using Octopus, SHA
const O = Octopus
println((pathof(O), VERSION, Threads.nthreads(), DEPOT_PATH[1], Base.JLOptions().check_bounds, ENV["CUDA_VISIBLE_DEVICES"]))
for T in (Float32, Float64)
    buf = IOBuffer()
    for order in (1, 2, 4, 8, 12, 16), h in T.((0.0, -0.0, 0.0131415, -0.811291)),
         n in (1, 2, 3, 5, 8, 9, 11), s in (0, 1, 2)
        kn = ntuple(i->T(s == 0 ? -0.0 : (-1)^i * i/7), n)
        ks = ntuple(i->T(s == 1 ? -0.0 : (-1)^(i+1) * i/5), n)
        write(buf, collect(O._curved_potential_coeffs(T, kn, ks, h, order)))
    end
    println((T, position(buf), bytes2hex(sha256(take!(buf)))))
    for (name,maker) in (
        :thin=> q -> ThinQuadrupoleSpec{T}(; k1l=q),
        :kicker=> q -> KickerSpec{T}(; hkick=q, vkick=-q),
        :solenoid=> q -> SolenoidSpec{T}(; h=0.18, L=1., ks=q, kn=(0.,q)),
        :dipole=> q -> SBendSpec{T}(; h=0.11, L=1., b0=q, nst=3, integrator_order=4),
        :kick=> q -> SBendSpec{T}(; h=0.11, L=1., b0=q, bend_model=:drift_kick, nst=3, integrator_order=4),
        :combined=> q -> SBendSpec{T}(; h=0.11, L=1., b0=q, kn=(0.11,q), e1=q, hface2=q, fint1=q,hgap1=0.01, bend_fringe_model=:sad, nst=3),
        :quad=> q -> QuadrupoleSpec{T}(; L=1.,k1=q),
        :face=> q -> QuadrupoleSpec{T}(; L=1.,k1=0.15,e1=q),
        :drift=> q -> DriftSpec{T}(; L=1.,h=1.6,b0=q)
    )
        for q in (0.,0.11,-0.07)
            op = try compile_runtime(maker(q)) catch err; err end
            if op isa Exception
                println((T,name,q,sprint(showerror,op)))
            else
                println((T,name,q,typeof(op).parameters[1:min(9,end)],sizeof(op)))
            end
        end
        op = try compile_runtime(maker(TurnValue([0.,0.11,-0.07];nominal=0.11,name="q"))) catch err; err end
        println((T,name,:dynamic,op isa Exception ? sprint(showerror,op) : string(typeof(op))))
    end
end
