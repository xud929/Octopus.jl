# Instrument-only. Private BigFloats, reused across terms. Reuse the
# original formation and series stopping rule. Specialize only real sums.
@eval Octopus begin
    function _perf_series(u2,seed,firstk,offset)
        acc=copy(seed)
        # Use distinct destinations. copy of a BigFloat may alias.
        term=seed
        tmp=BigFloat()
        next=BigFloat()
        product=BigFloat()
        neg=-u2
        mode=Base.MPFR.rounding_raw(BigFloat)
        for k in firstk:_EXACT_SIN_TERMS
            den=(2k+offset)*(2k+1+offset)
            ccall((:mpfr_div_ui,Base.MPFR.libmpfr),Cint,
                (Ref{BigFloat},Ref{BigFloat},Culong,Base.MPFR.MPFRRoundingMode),tmp,neg,den,mode)
            ccall((:mpfr_mul,Base.MPFR.libmpfr),Cint,
                (Ref{BigFloat},Ref{BigFloat},Ref{BigFloat},Base.MPFR.MPFRRoundingMode),product,term,tmp,mode)
            ccall((:mpfr_add,Base.MPFR.libmpfr),Cint,
                (Ref{BigFloat},Ref{BigFloat},Ref{BigFloat},Base.MPFR.MPFRRoundingMode),next,acc,product,mode)
            _series_settled(next,acc,product) && return next
            term=product
            next,acc=acc,next
        end
        return acc
    end
    function _form_curv_sin(::_ExactForms,h::BigFloat,L::BigFloat)
        u=h*L
        abs(u)<1 || return sin(u)/h
        L*_perf_series(u*u,one(u),1,0)
    end
    function _form_curv_vers(::_ExactForms,h::BigFloat,L::BigFloat)
        u=h*L
        abs(u)<1 || return 2*sin(u/2)^2/h
        L*u*_perf_series(u*u,one(u)/2,1,1)
    end
    function _form_curv_sin_excess(::_ExactForms,h::BigFloat,L::BigFloat)
        u=h*L
        abs(u)<1 || return (sin(u)-u)/h
        u2=u*u
        L*_perf_series(u2,-u2/6,2,0)
    end
end
for mode in (RoundNearest,RoundDown,RoundUp), a in (0.,exp2(-40.),.1,.99,-.2,1.,-1.)
    setrounding(BigFloat,mode) do
        for f in (O._form_curv_sin,O._form_curv_vers,O._form_curv_sin_excess)
            x=BigFloat(a)
            @assert isequal(f(O._ExactForms(),x,one(x)),invoke(f,Tuple{O._ExactForms,Any,Any},O._ExactForms(),x,one(x)))
        end
    end
end
println("63 exact recurrence comparisons passed")
