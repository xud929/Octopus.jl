# Re-run the public linearization on the Float32 elements. The optics
# entry uses a Float64 point and ComplexF64 perturbations. Compare directly
# with 256-bit dynamics from the same on-disk precision as the native arm.
include("sector.jl")

function check_optics()
    T = Float32
    open(joinpath(stage,"optics.tsv"),"w") do io
        emit(io,"nst","mode","point","arm","ratio4","ratio6","jac_error","state_error","defect","refine")
        for n in SC.GRID
            line,r = lattice(T,n)
            for (label,v) in ((:origin,zero.(SC.OFFSET)),(:offset,SC.OFFSET)), skew in (0.,K)
                p = Float64.(T.(v))
                exact,J,defect,refine = reference(r,skew,p)
                @assert max(defect,refine)<1e-36
                for (arm,step) in arms
                    f(x...) = tour(step,r,skew,x)
                    lm = one_turn_matrix(f;point=p)
                    @assert lm.provenance.method isa ComplexStepLinearization
                    M = lm.matrix
                    if arm==:production && iszero(skew)
                        live = one_turn_matrix(line;point=p)
                        @assert live.matrix==M && lm.provenance.fixed_point_residual==live.provenance.fixed_point_residual
                    end
                    emit(io,n,skew==0 ? :plain : :skew,label,arm,
                         stats(M[1:4,1:4]).row_ratio,stats(M).row_ratio,
                         Float64(maximum(abs,BigFloat.(M)-J)),Float64(maximum(abs,f(p...).-exact)),defect,refine)
                end
            end
            flush(io)
        end
    end
    println("complete")
end
setprecision(check_optics,BigFloat,256)
