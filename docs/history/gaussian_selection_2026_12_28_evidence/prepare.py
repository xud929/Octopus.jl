"""Adapt the frozen inputs, schedules and diagnostics to the production option.
Run in the project root with the output directory as argument, then execute
the generated probes in fresh Julia processes. No method overrides.
"""
from pathlib import Path
import sys
E=Path('docs/history/gaussian_2026_12_28_evidence')
D=Path(sys.argv[1])
D.mkdir(exist_ok=True,parents=True)
def change(a,b,count=1):
    global s
    assert s.count(a)==count,(a,s.count(a))
    s=s.replace(a,b)
def save(name):
    (D/name).write_text(s)
s=(E/'live/consumers.jl').read_text()
s=s[:s.index('module Standard')]+'''module Standard
    using Octopus
    const method=:standard
    include("probe_context.jl")
    include("addback_path.jl")
    include("task_timing.jl")
end
module Variant
    using Octopus
    const method=:quadrature
    include("probe_context.jl")
    include("addback_path.jl")
    include("task_timing.jl")
end
'''+s[s.index('const arms='):]
save('consumers.jl')
for name in ('addback.jl','task_timing.jl'):
    s=(E/'live'/name).read_text()
    save(name)
s=(E/'live/probe_context.jl').read_text()
change('options = (;slicing,','options = (;field_evaluator=method,slicing,')
change('    schedules=records','''    selected=records(:gaussian_field)
    @assert length(selected)==turns && all(v->v.requested===method && v.field_evaluator===method,selected)
    println("actual ",first(selected))
    schedules=records''')
save('probe_context.jl')
s=(E/'live/addback_path.jl').read_text()
change('pic=O.GaussianPICPoissonSolver(;grid=', 'solver=O.GaussianPICPoissonSolver(;field_evaluator=method,grid=')
change(' : Inf).pic',' : Inf)\n    pic=solver.pic\n    tag=O._solver_field_tag(solver)')
change('do_gauss=true))','do_gauss=true),tag)')
change('coupled,Float64,1,length(field.x))','coupled,Float64,1,length(field.x),tag)')
save('addback_path.jl')
s=(E/'weak/probe.jl').read_text()
change('include(abspath(ARGS[6]))','')
s=s[:s.index('# Scratch-only')]+'''function select(specs, candidate)
    map(specs) do spec
        spec isa ElementSpec{:gaussian_strong_beam} || return spec
        selected=deepcopy(spec)
        params(selected)[:field_evaluator]=candidate ? :quadrature : :standard
        selected
    end
end
'''+s[s.index('function fixture('):]
change('inside[i]=campaign_inside(v,eta,x,y)','inside[i]=(4eta<=ay*ay/v && radius[i]<=9 && 4eta<=ax*ax/v)')
change('ops=map(compile_runtime,specs)','ops=map(compile_runtime,select(specs,candidate))')
change('    candidate && (ops=Base.setindex(ops,alternate(ops[idx]),idx))','')
change('(g.thin.moments isa O.StrongTransverseMoments{T,:u2}) == candidate','g.field_evaluator === Val(candidate ? :quadrature : :standard)')
change('for fused in (GPU ? (false,) : (false,true))','for alt in (false,true), fused in (GPU ? (false,) : (false,true))')
change('task=task_control(specs,cfg.initial','task=task_control(select(specs,alt),cfg.initial')
change('compare!(arms[(false,fused)],cfg.initial,reference[(false,fused)]','compare!(arms[(alt,fused)],cfg.initial,reference[(alt,fused)]')
change('if !sorted && flat','if !sorted')
save('probe.jl')
s=(E/'weak/long.jl').read_text()
change('        println("result ",','        @assert screen\n        println("result ",')
save('long.jl')
s=(E/'windows.jl').read_text()
s=s[:s.index('if mode==')]+s[s.index('O.CUDA.functional()'):]
change('    op = only','''    el=deepcopy(el)
    params(el)[:field_evaluator]=mode=="candidate" ? :quadrature : :standard
    op = only''')
change('    radius =','    @assert O._field_name(op.field_evaluator) === params(el)[:field_evaluator]\n    radius =')
change('include_string(Main,src[','include_string(Main,replace(src[')
change('validation",src))-1])','validation",src))-1],"GaussianStrongBeamSpec(;"=>"GaussianStrongBeamSpec(; field_evaluator=Symbol(mode==\\"standard\\" ? :standard : :quadrature),"))')
save('windows.jl')
s=(E/'witness.jl').read_text()
s=s[:s.index('Base.include')]+'measure_witness("quadrature")\n'
change('GaussianStrongBeamSpec(;ns=1','GaussianStrongBeamSpec(;field_evaluator=Symbol(label),ns=1')
save('witness.jl')
s=(E/'live/resources_only.jl').read_text()
save('resources_only.jl')
s=(E/'live/consumer_resources.jl').read_text()
change('for M in arms\n    Base.include(M.O,joinpath(@__DIR__,"consumer_resource_hook.jl"))\nend',
       'Base.include(Standard.O,joinpath(@__DIR__,"consumer_resource_hook.jl"))')
save('consumer_resources.jl')
s=(E/'live/consumer_resource_hook.jl').read_text()
change('Main.Variant.O.campaign_inside(v,eta,x,y)','4eta<=min(sx*sx,sy*sy)/v && x*x+y*y<=9v')
change('length(args)==19','length(args)==20')
save('consumer_resource_hook.jl')
