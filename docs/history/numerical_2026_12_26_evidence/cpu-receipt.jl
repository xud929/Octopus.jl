using LinearAlgebra
println(unsafe_string(Base.JLOptions().cpu_target)," ",VERSION," Julia workers=",Threads.nthreads()," BLAS workers=",BLAS.get_num_threads()," BLAS config=",BLAS.get_config())
using Libdl
lib=Libdl.dlopen(only(BLAS.get_config().loaded_libs).libname)
f=Libdl.dlsym(lib,:openblas_get_corename64_)
println("OpenBLAS core=",unsafe_string(ccall(f,Cstring,())))
