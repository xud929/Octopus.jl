# As in the prior plane study, use the frozen inputs, exact wall probes,
# independent dense reference and rotating timings. Check the new limb sums.
include("../diagnostics_2026_12_27_evidence/probe.jl")
include("constant.jl")
raw(b) = (Int128.(Array(b.hi)) .<< HALF_BITS) .+ Int128.(Array(b.lo))

function deposit(x,y,route)
    T,n = eltype(x),length(x)
    z = zeros(T,n)
    a = route===:indexed ? (x,z,y,z,collect(n:-1:1)) : (x,z,y,z)
    s = setup((a,zero(T),1.,1.,T,7,7))
    b = Bins(n+256,7,7)
    fill!(b.loss,NaN)
    for pass in 1:2
        fill!(s.w.dropped,0)
        step!(s,b,Val(false))
        CUDA.synchronize()
        pass==1 && continue
        return raw(b), Array(s.w.rho), only(Array(s.w.dropped))
    end
end

function stress(T)
    for n in (1,7,8,31,32,33,255,256,257,170667)
        x = zeros(T,n)
        s = setup(((x,x,x,x),zero(T),1.,1.,T,7,7))
        b = Bins(n+256,7,7)
        fill!(b.loss,NaN)
        for pass in 1:2
            step!(s,b,Val(false))
            q = raw(b)
            @assert q[4,4] == Int128(n)<<FRACTION
            @assert count(!iszero,q)==1 && only(Array(s.w.dropped))==0
            @assert Array(s.w.rho)[4,4]==T(n)
        end
        row("pileup",T,n,FRACTION,raw(b)[4,4])
    end
end

function witnesses(T,route)
    # Same old tiny node, and a representable analogue for Float32.
    dx,dy = T===Float64 ? (2.0^-29,2.0^-30) : (2.0^-20,2.0^-21)
    x = fill(T(-.75+dx),511)
    y = fill(T(-.75+dy),511)
    a,r,d1 = deposit(x,y,route)
    b,s,d2 = deposit(vcat(x,zero(T)),vcat(y,zero(T)),route)
    @assert d1==d2==0 && s[4,4]==1 && r[4,4]==0
    @assert sum(a)==Int128(511)<<FRACTION && sum(b)==Int128(512)<<FRACTION
    b[4,4] -= Int128(UNIT)
    @assert a==b && r[2,2]==s[2,2]==511*16dx*dy
    row("boundary",T,route,r[2,2],s[2,2],d1,d2)

    n = 170667
    # Original missing-unit witness. Float32 uses its own nearest inputs.
    for y0 in (0.,-.5+.5/257)
        x0 = T(-.75+2.0^-49)
        q,r,d = deposit(fill(x0,n),fill(T(y0),n),route)
        @assert sum(q)==Int128(n)<<FRACTION && d==0
        X,Y = 4(BigFloat(x0)+1),4(BigFloat(T(y0))+1)
        hats = [n*max(0,1-abs(X-i))*max(0,1-abs(Y-j)) for i in 1:7,j in 1:7]
        err = maximum(abs.(BigFloat.(q)./UNIT .- hats))
        row("bias",T,route,x0,T(y0),sum(q)-(Int128(n)<<FRACTION),
            Float64(sum(BigFloat,r)-n),Float64(err),d)
    end
    T===Float64 || return
    # Even a mass-conserving grid can round an entire retained node away.
    for wall in (false,true)
        z = wall ? -1.0 : -.75
        x0,y0 = z+2.0^-33,z+2.0^-34
        q,r,d = deposit(fill(x0,n),fill(y0,n),route)
        i = wall ? 1 : 2
        ideal = n*2.0^-63
        @assert q[i,i]==0 && r[i,i]==0 && d==(wall ? n : 0)
        @assert sum(q)==(wall ? 0 : Int128(n)<<FRACTION)
        # Run both existing deposits on exactly these binary fractions.
        a = (fill(x0,n),zeros(n),fill(y0,n),zeros(n))
        sample = route===:indexed ? (a...,collect(n:-1:1)) : a
        s = setup((sample,0.,1.,1.,T,7,7))
        controls = map((nothing,scratch(T,n,7,7))) do buf
            fill!(s.w.dropped,0)
            step!(s,buf,Val(false))
            Array(s.w.rho)[i,i]
        end
        @assert all(==(ideal),controls)
        row("tiny",T,route,wall,ideal,controls...,r[i,i],d)
    end
end

# Only the accumulation, its scratch accounting and its witnesses change.
path = joinpath(@__DIR__,"../trajectory_2026_12_27_evidence/planes.jl")
text = read(path,String)
helpers = text[first(only(findall("function variant",text))):first(only(findall("function stress",text)))-1]
driver = last(split(text,"function profile3("))
driver = replace(driver,"scale_bits(n)"=>"FRACTION","sizeof(bins.q)"=>"sizeof(bins.hi)+sizeof(bins.lo)",
                 "    bias()"=>"    for T in (Float32,Float64), route in (:indexed,:gathered)\n        witnesses(T,route)\n    end")
include_string(Main,helpers*"function profile3("*driver,path)
