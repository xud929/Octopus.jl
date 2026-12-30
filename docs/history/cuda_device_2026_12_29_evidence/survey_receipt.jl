# Extract the survey's own Git lookup and both variables supplied to the header.
# Exercise real Git path resolution on a disposable copy and an archive inside it.
using Test
file=joinpath(pwd(),"profiling","gpu_element_survey.jl")
s=read(file,String)
a=first(findfirst("_slug(s) =",s))
b=first(findfirst("    println(\"gpu_element_survey: Octopus from",s))
body=replace(s[a:prevind(s,b)],"function run_survey()"=>"function receipt(OCTOPUS_SOURCE)")
# The original lookup uses a global directory. Test that version with the
# same current directory passed explicitly, retaining the exact pathspec.
body=replace(body,"_git(args...) = try"=>"_git(OCTOPUS_SOURCE,args...) = try",
              "_git(\""=>"_git(OCTOPUS_SOURCE,\"")
include_string(Main,body*"    return commit,dirty\nend\n",file)
@testset "Element survey identifies the loaded source" begin
    @test receipt(nothing)==("unknown","unknown")
    mktempdir() do root
        git(args...)=readchomp(`git -C $root $args`)
        git("init","-q")
        src=mkpath(joinpath(root,"src"))
        file=joinpath(src,"Octopus.jl")
        write(file,"module Octopus\nend\n")
        git("add","src")
        message=joinpath(root,"message")
        write(message,"test(survey): create isolated clean source fixture\n")
        git("-c","user.name=Survey fixture","-c","user.email=fixture@example.invalid",
            "-c","commit.gpgSign=false","-c","core.hooksPath=/dev/null","commit","-q","-F",message)
        head=git("rev-parse","HEAD")
        @test receipt(src)==(head,"clean")
        write(file,"module Octopus\n# changed\nend\n")
        @test receipt(src)==(head,"MODIFIED")
        git("add","src")
        @test receipt(src)==(head,"MODIFIED")
        alt=mkpath(joinpath(root,"result","archive","src"))
        cp(file,joinpath(alt,"Octopus.jl"))
        @test receipt(alt)==("unknown","unknown")
    end
end
