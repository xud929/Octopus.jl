s=read("test/parallel_driver.jl",String)
i=first(findfirst("function pw_write_shard_report(",s))
ex,_=Meta.parse(replace(s,"keep_going ? \"diagnostic-\$(lane)\" : lane"=>"lane"),i)
Core.eval(Main,ex)
