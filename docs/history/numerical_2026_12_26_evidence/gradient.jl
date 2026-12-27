# Independent transverse linearization of the eight-cell exact-dipole
# reference. Widen the actual Float64 curvature and splitting coefficients.
using Octopus, LinearAlgebra
const O = Octopus
function analytic(n)
    h = BigFloat(Float64(pi/8))
    d1,d2,k1,k2 = BigFloat.(O._forest_ruth_coefficients(Float64)) ./ n
    function plane(horizontal)
        function transport(d)
            horizontal || return BigFloat[1 d; 0 1]
            s,c = sincos(h*d)
            return BigFloat[c s/h; -h*s c]
        end
        function magnet(g)
            kick(t) = BigFloat[1 0; (horizontal ? -g : g)*t 1]
            a,b = transport(d1),transport(d2)
            return (a*kick(k1)*b*kick(k2)*b*kick(k1)*a)^n
        end
        d = BigFloat[1 0.25; 0 1]
        (d*magnet(-0.75)*d*magnet(0.75))^8
    end
    return cat(plane(true),plane(false);dims=(1,2))
end
function probe(n)
    b(g)=SBendSpec(L=1.,angle=pi/8,k1=g,integrator_order=4,nst=n,bend_model=:exact)
    d=DriftSpec(L=0.25)
    cell=(b(0.75),d,b(-0.75),d)
    line=BeamLine("CF",ntuple(i->cell[mod1(i,4)],32)...)
    full=one_turn_matrix(line).matrix[1:4,1:4]
    onecell=one_turn_matrix(BeamLine("cell",cell...)).matrix[1:4,1:4]
    S=BigFloat.(O._symplectic_form(4))
    ideal=analytic(n)
    @assert norm(ideal'*S*ideal-S) < big"1e-65"
    for (kind,M) in (("full",full),("power",Float64.(BigFloat.(onecell)^8)),("analytic",Float64.(ideal)))
        scaled=O._scale_map(O._reciprocal_scaling(M,:auto),M)
        err=O._symplectic_defect(scaled)
        println(join((n,kind,err.row_ratio,err.frobenius,Float64(maximum(abs,BigFloat.(M)-ideal)),
                     det(M[1:2,1:2])-1,det(M[3:4,3:4])-1),'\t'))
    end
    flush(stdout)
end
setprecision(BigFloat,256) do
    foreach(probe,(1,2,4,8,16,32))
end
