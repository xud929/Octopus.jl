# CUDA implementation of the spectral sine-series strong-strong collision.
#
# cuFFT has no native DST/DCT, so the Dirichlet sine transform (RODFT00) and the
# cosine derivative (REDFT00) are built from complex FFTs of symmetric extensions:
#   DST-I(a)[k] = -imag(FFT(odd_ext(a))[k])          (matches FFTW RODFT00)
#   DCT-I(c)[k] =  real(FFT(even_ext(c))[k])          (matches FFTW REDFT00)
# both verified to machine precision against FFTW. The same FFT plan/size serves
# the DST and the DCT along a given dimension (only the extension sign differs),
# so one plan per dimension covers the whole field solve. The field solve itself
# reproduces the CPU _spectral_field_grid! path bit-for-bit up to FP rounding.

if _HAS_CUDA
    @eval begin

        # --- deposit / interpolate / scatter kernels ---------------------------
        # All three deposit kernels count the charge their CIC stencils clip at
        # the Dirichlet wall into `dropped`, a one-element Float64 device
        # accumulator on the workspace (R9 tripwire, CPU twin
        # `_spectral_deposit_tripwire`). The CPU path warns from the grid-total
        # deficit per solve, but a per-solve device sum would synchronize the
        # stream, so here each thread accumulates the stencil weight it skipped:
        # written charge is summed in the same term order as the full stencil
        # total, so the difference is exactly 0.0 when every node lands in the
        # box, and no atomic fires in that common case. The collide entry
        # points zero the accumulator, and flush one aggregate warning per
        # collision (audit 2026-08-05, U9-1).
        #
        # That differencing argument holds only while the weights are WELL
        # CONDITIONED, which the 2026-08-05_b audit found is exactly where the
        # tripwire was needed least. `_grid_floor` returns `_GRID_REJECT`
        # (-2.31e18) for |X| >= 1e15 or a non-finite coordinate; then
        # `wx = X - i ~ 2.31e18`, the literal 1 falls below its ulp, so
        # `(1 - wx)` rounds to exactly `-wx`, all four weights cancel and
        # `clipped` is exactly 0.0 — the atomic never fires. For NaN the
        # difference is NaN and `NaN > 0` is false. Measured:
        #
        #   X       1-wx == -wx   clipped   fires?
        #   1e13    false          1.0       yes
        #   1e15    TRUE           0.0       NO
        #   NaN     false          NaN       NO
        #   Inf     TRUE           NaN       NO
        #
        # i.e. silent for the three worst inputs, in the blow-up regime R9
        # exists for, while the CPU twin's conservation check (`ns - sum(rho)`)
        # counts each such particle as a full unit. `_cuda_spectral_clipped`
        # restores that: a rejected index or non-finite weight deposits nothing,
        # so it dropped its whole unit charge. Shared by all three kernels
        # rather than hand-copied into each (AGENTS.md: derive, don't copy).
        @inline function _cuda_spectral_clipped(w11, w21, w12, w22, written, i, j, wx, wy)
            lost = (i == _GRID_REJECT) | (j == _GRID_REJECT) |
                   !isfinite(wx) | !isfinite(wy)
            return lost ? one(w11) : (w11 + w21 + w12 + w22 - written)
        end

        function _cuda_spectral_deposit_kernel!(rho, sx, sy, Lx, Ly, hx, hy, Nx, Ny, dropped)
            p = (CUDA.blockIdx().x - 1) * CUDA.blockDim().x + CUDA.threadIdx().x
            p <= length(sx) || return nothing
            X = (sx[p] + Lx) / hx; Y = (sy[p] + Ly) / hy
            i = _grid_floor(X); j = _grid_floor(Y)
            wx = X - i; wy = Y - j
            @inbounds begin
                w11 = (1 - wx) * (1 - wy); w21 = wx * (1 - wy)
                w12 = (1 - wx) * wy;       w22 = wx * wy
                written = zero(w11)
                if 1 <= i <= Nx && 1 <= j <= Ny
                    CUDA.@atomic rho[i, j] += w11; written += w11
                end
                if 1 <= i + 1 <= Nx && 1 <= j <= Ny
                    CUDA.@atomic rho[i + 1, j] += w21; written += w21
                end
                if 1 <= i <= Nx && 1 <= j + 1 <= Ny
                    CUDA.@atomic rho[i, j + 1] += w12; written += w12
                end
                if 1 <= i + 1 <= Nx && 1 <= j + 1 <= Ny
                    CUDA.@atomic rho[i + 1, j + 1] += w22; written += w22
                end
                clipped = _cuda_spectral_clipped(w11, w21, w12, w22, written, i, j, wx, wy)
                clipped > 0 && CUDA.@atomic dropped[1] += Float64(clipped)
            end
            return nothing
        end

        function _cuda_spectral_interp_scatter_kernel!(px, py, idx, Exg, Eyg, fx, fy,
                                                       Lx, Ly, hx, hy, Nx, Ny, a)
            k = (CUDA.blockIdx().x - 1) * CUDA.blockDim().x + CUDA.threadIdx().x
            k <= length(fx) || return nothing
            X = (fx[k] + Lx) / hx; Y = (fy[k] + Ly) / hy
            i = _grid_floor(X); j = _grid_floor(Y)
            wx = X - i; wy = Y - j
            ex = zero(eltype(px)); ey = zero(eltype(py))
            @inbounds begin
                if 1 <= i <= Nx && 1 <= j <= Ny;         c = (1 - wx) * (1 - wy); ex += c * Exg[i, j]; ey += c * Eyg[i, j]; end
                if 1 <= i + 1 <= Nx && 1 <= j <= Ny;     c = wx * (1 - wy);       ex += c * Exg[i + 1, j]; ey += c * Eyg[i + 1, j]; end
                if 1 <= i <= Nx && 1 <= j + 1 <= Ny;     c = (1 - wx) * wy;       ex += c * Exg[i, j + 1]; ey += c * Eyg[i, j + 1]; end
                if 1 <= i + 1 <= Nx && 1 <= j + 1 <= Ny; c = wx * wy;             ex += c * Exg[i + 1, j + 1]; ey += c * Eyg[i + 1, j + 1]; end
                p = idx[k]
                px[p] += a * ex   # idx unique within a slice: no atomic needed
                py[p] += a * ey
            end
            return nothing
        end

        function _cuda_spectral_interp_scatter_6d_kernel!(
                x, px, y, py, z, pz, idx,
                PhigL, ExgL, EygL, PhigR, ExgR, EygR,
                center_source, field_lb, field_rb, Lx, Ly, hx, hy, Nx, Ny, a)
            k = (CUDA.blockIdx().x - 1) * CUDA.blockDim().x + CUDA.threadIdx().x
            k <= length(idx) || return nothing
            p = idx[k]
            @inbounds begin
                xv = x[p]; pxv = px[p]
                yv = y[p]; pyv = py[p]
                zv = z[p]; pzv = pz[p]

                s = 0.5 * (zv - center_source)
                xd = xv + s * pxv
                yd = yv + s * pyv
                pzv -= 0.25 * (pxv * pxv + pyv * pyv)

                X = (xd + Lx) / hx
                Y = (yd + Ly) / hy
                i = _grid_floor(X)
                j = _grid_floor(Y)
                wx = X - i
                wy = Y - j
                phiL = zero(eltype(x)); exL = zero(eltype(x)); eyL = zero(eltype(x))
                phiR = zero(eltype(x)); exR = zero(eltype(x)); eyR = zero(eltype(x))
                if 1 <= i <= Nx && 1 <= j <= Ny
                    c = (1 - wx) * (1 - wy)
                    phiL += c * PhigL[i, j]; exL += c * ExgL[i, j]; eyL += c * EygL[i, j]
                    phiR += c * PhigR[i, j]; exR += c * ExgR[i, j]; eyR += c * EygR[i, j]
                end
                if 1 <= i + 1 <= Nx && 1 <= j <= Ny
                    c = wx * (1 - wy)
                    phiL += c * PhigL[i + 1, j]; exL += c * ExgL[i + 1, j]; eyL += c * EygL[i + 1, j]
                    phiR += c * PhigR[i + 1, j]; exR += c * ExgR[i + 1, j]; eyR += c * EygR[i + 1, j]
                end
                if 1 <= i <= Nx && 1 <= j + 1 <= Ny
                    c = (1 - wx) * wy
                    phiL += c * PhigL[i, j + 1]; exL += c * ExgL[i, j + 1]; eyL += c * EygL[i, j + 1]
                    phiR += c * PhigR[i, j + 1]; exR += c * ExgR[i, j + 1]; eyR += c * EygR[i, j + 1]
                end
                if 1 <= i + 1 <= Nx && 1 <= j + 1 <= Ny
                    c = wx * wy
                    phiL += c * PhigL[i + 1, j + 1]; exL += c * ExgL[i + 1, j + 1]; eyL += c * EygL[i + 1, j + 1]
                    phiR += c * PhigR[i + 1, j + 1]; exR += c * ExgR[i + 1, j + 1]; eyR += c * EygR[i + 1, j + 1]
                end

                denom = field_rb - field_lb
                hzi = (!isfinite(denom) || denom == zero(denom)) ? zero(denom) : inv(denom)
                zbias = hzi == zero(hzi) ? eltype(x)(0.5) : field_rb * hzi
                zL = min(max(-zv * hzi + zbias, zero(eltype(x))), one(eltype(x)))
                zR = one(eltype(x)) - zL
                pxn = pxv + a * (zL * exL + zR * exR)
                pyn = pyv + a * (zL * eyL + zR * eyR)
                pzn = pzv + a * (phiL - phiR) * hzi

                sback = 0.5 * (center_source - zv)
                x[p] = xd + sback * pxn
                y[p] = yd + sback * pyn
                px[p] = pxn
                py[p] = pyn
                pz[p] = pzn + 0.25 * (pxn * pxn + pyn * pyn)
            end
            return nothing
        end

        # --- cached workspace (plans + buffers) --------------------------------
        mutable struct _SpectralCudaWS{T,P1,P2}
            Nx::Int; Ny::Int; a::Float64; b::Float64
            al::CUDA.CuMatrix{T}         # (Nx,1)
            bm::CUDA.CuMatrix{T}         # (1,Ny)
            G::CUDA.CuMatrix{T}          # Nx×Ny
            rho::CUDA.CuMatrix{T}
            # Real symmetric extensions + their real-FFT (rfft) half-spectra. The DST/DCT
            # are computed from a real FFT of the real odd/even extension: half the FFT
            # cost and half the extension memory traffic of a complex FFT of a complex
            # extension (verified bit-identical to the complex path).
            er1::CUDA.CuMatrix{T}             # (2(Nx+1))×Ny  real ext, dim1
            c1::CUDA.CuMatrix{Complex{T}}     # (Nx+2)×Ny     rfft output, dim1
            er2::CUDA.CuMatrix{T}             # Nx×(2(Ny+1))  real ext, dim2
            c2::CUDA.CuMatrix{Complex{T}}     # Nx×(Ny+2)     rfft output, dim2
            s1::CUDA.CuMatrix{T}; s2::CUDA.CuMatrix{T}; s3::CUDA.CuMatrix{T}   # Nx×Ny scratch
            # Reused left/right potential+field output buffers for the 6D map, so the
            # per-slice-pair field solves allocate nothing.
            PhigL::CUDA.CuMatrix{T}; ExgL::CUDA.CuMatrix{T}; EygL::CUDA.CuMatrix{T}
            PhigR::CUDA.CuMatrix{T}; ExgR::CUDA.CuMatrix{T}; EygR::CUDA.CuMatrix{T}
            # Preallocated luminosity accumulators (fixed Nx×Ny) and a reusable
            # snapshot of the one source slice that a direction modifies before the
            # other direction/luminosity reads it (grown on demand).
            qlum1::CUDA.CuMatrix{T}; qlum2::CUDA.CuMatrix{T}
            snapx::CUDA.CuVector{T}; snappx::CUDA.CuVector{T}
            snapy::CUDA.CuVector{T}; snappy::CUDA.CuVector{T}
            # Pooled replacements for what the luminosity used to allocate per
            # slice pair (2026-10-18 audit, F-40; fix batch 4b): `snapdx`/`snapdy`
            # hold the snapshot DRIFTED to the luminosity plane for the 6D
            # extrema (four fresh `v2x .+ v2px .* s2` temporaries per pair before,
            # `4 * n1 * N2 * 8` bytes per collide, 19.2 MiB at 40,000 particles
            # and 15 slices), `lumq1`/`lumq2` are the transverse route's two
            # deposit grids (two fresh `nx x ny` grids and their product per pair
            # before, 22.1 MiB of a 25.2 MiB collide). Typed `Any` because their
            # element type is the BROADCAST's, not the workspace's: under
            # `field_precision = :single` the snapshot is Float32 while the
            # coordinates stay Float64, so the drift is Float64 and the
            # transverse grids are coordinate-typed; a buffer at the workspace
            # type would have rounded both (the `:single` rounding class is
            # unit J's F-33, not this fix's). `_cuda_spectral_drift_buffers!`
            # and `_cuda_spectral_lum_grids!` (re)allocate them on a type or
            # size change and hand them back typed.
            snapdx::Any; snapdy::Any
            lumq1::Any; lumq2::Any
            # One-element accumulator for charge the deposit kernels clip at the
            # Dirichlet wall (R9 tripwire; zeroed and flushed per collision).
            dropped::CUDA.CuVector{Float64}
            pr1::P1; pr2::P2
        end

        function _SpectralCudaWS(::Type{T}, Nx::Int, Ny::Int) where {T}
            # The mesh-width advisory, on this backend: cuFFT pays the same
            # non-smooth logical-size tax as FFTW (2.7x per whole solve at
            # (256,256) against (255,255), measured 2026-10-18) and this
            # constructor built its plans with no note and no receipt while the
            # CPU twin's recorded one (2026-10-18 audit, F-34; fix batch 4b).
            _spectral_note_grid_size(Nx, Ny, CUDABackend)
            er1 = CUDA.zeros(T, 2 * (Nx + 1), Ny)
            er2 = CUDA.zeros(T, Nx, 2 * (Ny + 1))
            c1 = CUDA.zeros(Complex{T}, Nx + 2, Ny)
            c2 = CUDA.zeros(Complex{T}, Nx, Ny + 2)
            pr1 = plan_rfft(er1, 1)
            pr2 = plan_rfft(er2, 2)
            zz() = CUDA.zeros(T, Nx, Ny)
            zv() = CUDA.zeros(T, 0)
            return _SpectralCudaWS{T,typeof(pr1),typeof(pr2)}(
                Nx, Ny, NaN, NaN,
                CUDA.zeros(T, Nx, 1), CUDA.zeros(T, 1, Ny), zz(),
                zz(), er1, c1, er2, c2,
                zz(), zz(), zz(),
                zz(), zz(), zz(), zz(), zz(), zz(),
                zz(), zz(), zv(), zv(), zv(), zv(),
                nothing, nothing, nothing, nothing,
                CUDA.zeros(Float64, 1), pr1, pr2)
        end

        # Grow the reusable source-snapshot buffers to at least length n.
        function _cuda_spectral_ensure_snap!(ws::_SpectralCudaWS{T}, n::Int) where {T}
            if length(ws.snapx) < n
                ws.snapx = CUDA.zeros(T, n); ws.snappx = CUDA.zeros(T, n)
                ws.snapy = CUDA.zeros(T, n); ws.snappy = CUDA.zeros(T, n)
            end
            return ws
        end

        # The pooled drift buffers of the 6D luminosity extrema, element type
        # `RT` (the drift broadcast's result type), at least length n (F-40).
        function _cuda_spectral_drift_buffers!(ws::_SpectralCudaWS, ::Type{RT}, n::Int) where {RT}
            if !(ws.snapdx isa CUDA.CuVector{RT}) || length(ws.snapdx::CUDA.CuVector{RT}) < n
                ws.snapdx = CUDA.zeros(RT, n); ws.snapdy = CUDA.zeros(RT, n)
            end
            return ws.snapdx::CUDA.CuVector{RT}, ws.snapdy::CUDA.CuVector{RT}
        end

        # The pooled transverse luminosity grids, element type `T` (the
        # coordinates'), shape `nx x ny`, zeroed (F-40).
        function _cuda_spectral_lum_grids!(ws::_SpectralCudaWS, ::Type{T}, nx::Int, ny::Int) where {T}
            if !(ws.lumq1 isa CUDA.CuMatrix{T}) || size(ws.lumq1::CUDA.CuMatrix{T}) != (nx, ny)
                ws.lumq1 = CUDA.zeros(T, nx, ny); ws.lumq2 = CUDA.zeros(T, nx, ny)
            end
            q1 = ws.lumq1::CUDA.CuMatrix{T}; q2 = ws.lumq2::CUDA.CuMatrix{T}
            CUDA.fill!(q1, 0); CUDA.fill!(q2, 0)
            return q1, q2
        end

        mutable struct _SpectralCudaWSLease
            workspace::Any
            ready::Any
            device::Int
            in_use::Bool
            has_ready_event::Bool
        end

        const _SPECTRAL_CUDA_WS_CACHE =
            Dict{Tuple{Int,DataType,Int,Int},Vector{_SpectralCudaWSLease}}()
        const _SPECTRAL_CUDA_WS_LOCK = ReentrantLock()

        _spectral_cuda_device_id() =
            Int(CUDA.deviceid(CUDA.device()))
        _spectral_cuda_cache_key(::Type{T}, Nx::Int, Ny::Int,
                                 device::Int=_spectral_cuda_device_id()) where {T} =
            (device, T, Nx, Ny)

        function _acquire_spectral_cuda_ws(
                ::Type{T}, Nx::Int, Ny::Int) where {T}
            device = _spectral_cuda_device_id()
            key = _spectral_cuda_cache_key(T, Nx, Ny, device)
            lease, wait_for_ready = lock(_SPECTRAL_CUDA_WS_LOCK) do
                leases = get!(
                    () -> _SpectralCudaWSLease[],
                    _SPECTRAL_CUDA_WS_CACHE, key)
                for candidate in leases
                    candidate.in_use && continue
                    candidate.in_use = true
                    return candidate, candidate.has_ready_event
                end
                candidate = _SpectralCudaWSLease(
                    _SpectralCudaWS(T, Nx, Ny),
                    CUDA.CuEvent(CUDA.EVENT_DISABLE_TIMING),
                    device, true, false)
                push!(leases, candidate)
                return candidate, false
            end
            # A prior borrower may have returned before its task-local CUDA
            # stream completed. A device-side wait preserves asynchrony without
            # exposing its scratch arrays to concurrent kernels.
            wait_for_ready && CUDA.wait(lease.ready, CUDA.stream())
            return lease
        end

        function _release_spectral_cuda_ws!(lease::_SpectralCudaWSLease)
            current_device = _spectral_cuda_device_id()
            current_device == lease.device || error(
                "spectral CUDA workspace acquired on device $(lease.device) " *
                "but released on device $(current_device)")
            # Record before publishing the lease as free. A subsequent borrower
            # waits on this event in its own stream.
            CUDA.record(lease.ready, CUDA.stream())
            lock(_SPECTRAL_CUDA_WS_LOCK) do
                lease.in_use || error(
                    "spectral CUDA workspace lease was released twice")
                lease.has_ready_event = true
                lease.in_use = false
            end
            return nothing
        end

        function _spectral_cuda_setbox!(ws::_SpectralCudaWS{T}, a::Float64, b::Float64) where {T}
            (ws.a == a && ws.b == b) && return ws
            Nx, Ny = ws.Nx, ws.Ny
            ws.al .= CUDA.CuArray(reshape(T[l * pi / a for l in 1:Nx], Nx, 1))
            ws.bm .= CUDA.CuArray(reshape(T[m * pi / b for m in 1:Ny], 1, Ny))
            ws.G .= 1 ./ (ws.al .^ 2 .+ ws.bm .^ 2)
            ws.a = a; ws.b = b
            return ws
        end

        # Host half of the R9 deposit tripwire: read the clipped-charge
        # accumulator the deposit kernels fill and warn with the CPU tripwire's
        # message. `ndep` is the collision's total deposit count (source
        # particles summed over every deposit launched), so the reported
        # fraction is relative to all deposited charge. One aggregate warning
        # per collision -- the CPU path warns per solve -- because a per-solve
        # readback would synchronize the stream the solves pipeline on.
        # `ndep` counts only deposits that CAN clip (2026-08-05_b audit, U11-2).
        # The luminosity-grid deposits used to be in this denominator, and their
        # box covers its own extrema by construction, so they contribute exactly
        # zero to the numerator while inflating the divisor -- at the recorded R9
        # configuration a third of a 3072 denominator was inert padding, and the
        # same physical event read 8.5x quieter than on the CPU (CPU worst-solve
        # 8.3155e-01 against CUDA 9.7291e-02). The aggregate dropped CHARGE was
        # always exactly right (298.876726 on both); it is the fraction, and
        # therefore the severity a reader infers, that was diluted.
        #
        # The remaining difference is scope and is now stated in the payload
        # rather than left implicit (U11-3): the CPU warns per solve with that
        # solve's own source count, this warns once per collision over every
        # clipping deposit in it. Both carry `nsource` and `dropped_fraction` so
        # one grep finds both backends, and `scope` says which question the
        # number answers.
        #
        # Reported through `_spectral_box_coverage_event!`, the CPU tripwire's
        # own path: a `:spectral_box_coverage` receipt per flush beside the
        # budgeted warning, so a reader of the run sees the dropped charge after
        # the warning's `maxlog` has run out (2026-10-18 audit, F-36).
        function _cuda_spectral_deposit_tripwire_flush!(ws::_SpectralCudaWS, ndep::Int, Lx, Ly)
            ndep > 0 || return nothing
            dropped = Array(ws.dropped)[1]
            if dropped > 1.0e-9 * ndep
                _spectral_box_coverage_event!(CUDABackend, :clipped_charge;
                                              dropped_fraction=dropped / ndep, nsource=ndep,
                                              scope=:collision_aggregate, box=(Lx, Ly))
            end
            return nothing
        end

        # Fused symmetric-extension build. The DST/DCT of A along a dimension is
        # computed from a real FFT of A's odd (sign=-1) or even (sign=+1) real extension
        # of length 2(N+1): [0, A[1..N], 0, sign*A[N..1]]. Building the whole extension
        # in one kernel (instead of fill! + two strided copies + a reversed-index copy)
        # removes the transform's dominant overhead. 2D grid indexing (column c =
        # blockIdx().y) avoids a per-thread integer division/modulo.
        function _cuda_ext1_kernel!(ext, A, Nx, Ny, sign)
            r = (CUDA.blockIdx().x - 1) * CUDA.blockDim().x + CUDA.threadIdx().x
            c = CUDA.blockIdx().y
            (r <= 2Nx + 2 && c <= Ny) || return nothing
            @inbounds begin
                v = zero(eltype(A))
                if 2 <= r <= Nx + 1
                    v = A[r - 1, c]
                elseif Nx + 3 <= r <= 2Nx + 2
                    v = sign * A[2Nx + 3 - r, c]
                end
                ext[r, c] = v
            end
            return nothing
        end
        function _cuda_ext2_kernel!(ext, A, Nx, Ny, sign)
            r = (CUDA.blockIdx().x - 1) * CUDA.blockDim().x + CUDA.threadIdx().x
            c = CUDA.blockIdx().y
            (r <= Nx && c <= 2Ny + 2) || return nothing
            @inbounds begin
                v = zero(eltype(A))
                if 2 <= c <= Ny + 1
                    v = A[r, c - 1]
                elseif Ny + 3 <= c <= 2Ny + 2
                    v = sign * A[r, 2Ny + 3 - c]
                end
                ext[r, c] = v
            end
            return nothing
        end

        _cuda_ext1_build!(ws, A, sign) = (CUDA.@cuda threads=256 blocks=(cld(2 * (ws.Nx + 1), 256), ws.Ny) _cuda_ext1_kernel!(ws.er1, A, ws.Nx, ws.Ny, sign))
        _cuda_ext2_build!(ws, A, sign) = (CUDA.@cuda threads=256 blocks=(cld(ws.Nx, 256), 2 * (ws.Ny + 1)) _cuda_ext2_kernel!(ws.er2, A, ws.Nx, ws.Ny, sign))

        # Fused, coalesced extract of the transform result from the interior rows/cols
        # of the rfft half-spectrum: out[r,c] = cim*imag(z) + cre*real(z), with the
        # final field scale folded in (saves a separate scaling kernel per solve and
        # replaces the strided `imag.(c[2:N+1,:])` broadcast with a contiguous write).
        function _cuda_extract1_kernel!(out, c1, Nx, Ny, cim, cre)
            r = (CUDA.blockIdx().x - 1) * CUDA.blockDim().x + CUDA.threadIdx().x
            c = CUDA.blockIdx().y
            (r <= Nx && c <= Ny) || return nothing
            @inbounds begin
                z = c1[r + 1, c]
                out[r, c] = cim * imag(z) + cre * real(z)
            end
            return nothing
        end
        function _cuda_extract2_kernel!(out, c2, Nx, Ny, cim, cre)
            r = (CUDA.blockIdx().x - 1) * CUDA.blockDim().x + CUDA.threadIdx().x
            c = CUDA.blockIdx().y
            (r <= Nx && c <= Ny) || return nothing
            @inbounds begin
                z = c2[r, c + 1]
                out[r, c] = cim * imag(z) + cre * real(z)
            end
            return nothing
        end
        _cuda_extract1!(out, ws, cim, cre) = (CUDA.@cuda threads=256 blocks=(cld(ws.Nx, 256), ws.Ny) _cuda_extract1_kernel!(out, ws.c1, ws.Nx, ws.Ny, cim, cre))
        _cuda_extract2!(out, ws, cim, cre) = (CUDA.@cuda threads=256 blocks=(cld(ws.Nx, 256), ws.Ny) _cuda_extract2_kernel!(out, ws.c2, ws.Nx, ws.Ny, cim, cre))

        # DST-I along dim1: out = scale * (-imag(rfft(odd_ext1(A))))[2:Nx+1]
        function _cuda_dst1!(out, ws::_SpectralCudaWS{T}, A, scale=one(T)) where {T}
            _cuda_ext1_build!(ws, A, -one(T))
            mul!(ws.c1, ws.pr1, ws.er1)
            _cuda_extract1!(out, ws, -scale, zero(T))
            return out
        end
        # DST-I along dim2
        function _cuda_dst2!(out, ws::_SpectralCudaWS{T}, A, scale=one(T)) where {T}
            _cuda_ext2_build!(ws, A, -one(T))
            mul!(ws.c2, ws.pr2, ws.er2)
            _cuda_extract2!(out, ws, -scale, zero(T))
            return out
        end
        # cosine derivative along dim1: out = scale * real(rfft(even_ext1(A)))[2:Nx+1] / 2
        function _cuda_cosderiv1!(out, ws::_SpectralCudaWS{T}, A, scale=one(T)) where {T}
            _cuda_ext1_build!(ws, A, one(T))
            mul!(ws.c1, ws.pr1, ws.er1)
            _cuda_extract1!(out, ws, zero(T), scale * T(0.5))
            return out
        end
        # cosine derivative along dim2
        function _cuda_cosderiv2!(out, ws::_SpectralCudaWS{T}, A, scale=one(T)) where {T}
            _cuda_ext2_build!(ws, A, one(T))
            mul!(ws.c2, ws.pr2, ws.er2)
            _cuda_extract2!(out, ws, zero(T), scale * T(0.5))
            return out
        end

        # Field of one directed interaction; allocates fresh Exg/Eyg device
        # matrices per call (this comment once claimed ws-buffer reuse the
        # code does not perform — 2026-08-05 audit, U9-3).
        function _cuda_spectral_field!(ws::_SpectralCudaWS{T}, sx, sy, Lx, Ly) where {T}
            Nx, Ny = ws.Nx, ws.Ny
            a = 2Lx; b = 2Ly; hx = a / (Nx + 1); hy = b / (Ny + 1); ns = length(sx)
            _spectral_cuda_setbox!(ws, Float64(a), Float64(b))
            CUDA.fill!(ws.rho, 0)
            threads = 256
            # An empty source deposits nothing; it must not CRASH (2026-08-05_b
            # audit, U11-5). `blocks = cld(ns, threads)` is 0 at ns = 0 and CUDA
            # rejects the launch with "Grid dimensions CuDim3(0x0,0x1,0x1) are
            # not positive", while the `ns > 0 ? ... : ...` normalisation below
            # reads as a guarantee that this case is handled -- the CPU twin
            # genuinely handles it and the CUDA side copied the ternary without
            # the branch it belongs to. Only the LAUNCH is skipped: `rho` has
            # just been zeroed, and the transforms of a zero source give the
            # zero field, which is the right answer. Returning early instead
            # would leave the field arrays holding the previous call's values.
            # Unreachable through `collide!` today because both entry points
            # skip empty slices, so this closes a latent trap.
            ns > 0 &&
            CUDA.@cuda threads=threads blocks=cld(ns, threads) _cuda_spectral_deposit_kernel!(
                ws.rho, sx, sy, T(Lx), T(Ly), T(hx), T(hy), Nx, Ny, ws.dropped)
            # rholm = DST2(DST1(rho)) / (a*b*ns) ; philm = -rholm .* G  (store in s1)
            _cuda_dst1!(ws.s2, ws, ws.rho)
            _cuda_dst2!(ws.s1, ws, ws.s2)
            invn = T(ns > 0 ? 1 / (a * b * ns) : 1 / (a * b))
            @. ws.s1 = -(ws.s1 * invn) * ws.G            # philm in s1
            scale = T(_SPECTRAL_FIELD_SCALE_GRID)
            # Exg = -scale * cosderiv1( al .* DST2(philm) )
            _cuda_dst2!(ws.s2, ws, ws.s1)
            @. ws.s2 = ws.al * ws.s2
            Exg = CUDA.similar(ws.rho); _cuda_cosderiv1!(Exg, ws, ws.s2); @. Exg = -scale * Exg
            # Eyg = -scale * cosderiv2( DST1(philm) .* bm )
            _cuda_dst1!(ws.s2, ws, ws.s1)
            @. ws.s2 = ws.s2 * ws.bm
            Eyg = CUDA.similar(ws.rho); _cuda_cosderiv2!(Eyg, ws, ws.s2); @. Eyg = -scale * Eyg
            return Exg, Eyg, T(hx), T(hy)
        end

        # Deposit gathered source-slice particles (contiguous `sx`,`spx`,`sy`,`spy`
        # snapshots) after a virtual drift by `drift`, so the drift is folded into the
        # deposit and the 6D path never allocates a per-plane drifted source array.
        function _cuda_spectral_deposit_drift_kernel!(rho, sx, spx, sy, spy, drift,
                                                      Lx, Ly, hx, hy, Nx, Ny, dropped)
            t = (CUDA.blockIdx().x - 1) * CUDA.blockDim().x + CUDA.threadIdx().x
            t <= length(sx) || return nothing
            @inbounds begin
                X = (sx[t] + spx[t] * drift + Lx) / hx
                Y = (sy[t] + spy[t] * drift + Ly) / hy
                i = _grid_floor(X); j = _grid_floor(Y)
                wx = X - i; wy = Y - j
                w11 = (1 - wx) * (1 - wy); w21 = wx * (1 - wy)
                w12 = (1 - wx) * wy;       w22 = wx * wy
                written = zero(w11)
                if 1 <= i <= Nx && 1 <= j <= Ny
                    CUDA.@atomic rho[i, j] += w11; written += w11
                end
                if 1 <= i + 1 <= Nx && 1 <= j <= Ny
                    CUDA.@atomic rho[i + 1, j] += w21; written += w21
                end
                if 1 <= i <= Nx && 1 <= j + 1 <= Ny
                    CUDA.@atomic rho[i, j + 1] += w12; written += w12
                end
                if 1 <= i + 1 <= Nx && 1 <= j + 1 <= Ny
                    CUDA.@atomic rho[i + 1, j + 1] += w22; written += w22
                end
                clipped = _cuda_spectral_clipped(w11, w21, w12, w22, written, i, j, wx, wy)
                clipped > 0 && CUDA.@atomic dropped[1] += Float64(clipped)
            end
            return nothing
        end

        # Same deposit but reading the source straight from the beam rep via slice
        # indices `idx` (no compact gather), matching the PIC indexed-wavefront path.
        function _cuda_spectral_deposit_idx_kernel!(rho, x, px, y, py, idx, drift,
                                                    Lx, Ly, hx, hy, Nx, Ny, dropped)
            t = (CUDA.blockIdx().x - 1) * CUDA.blockDim().x + CUDA.threadIdx().x
            t <= length(idx) || return nothing
            @inbounds begin
                p = idx[t]
                X = (x[p] + px[p] * drift + Lx) / hx
                Y = (y[p] + py[p] * drift + Ly) / hy
                i = _grid_floor(X); j = _grid_floor(Y)
                wx = X - i; wy = Y - j
                w11 = (1 - wx) * (1 - wy); w21 = wx * (1 - wy)
                w12 = (1 - wx) * wy;       w22 = wx * wy
                written = zero(w11)
                if 1 <= i <= Nx && 1 <= j <= Ny
                    CUDA.@atomic rho[i, j] += w11; written += w11
                end
                if 1 <= i + 1 <= Nx && 1 <= j <= Ny
                    CUDA.@atomic rho[i + 1, j] += w21; written += w21
                end
                if 1 <= i <= Nx && 1 <= j + 1 <= Ny
                    CUDA.@atomic rho[i, j + 1] += w12; written += w12
                end
                if 1 <= i + 1 <= Nx && 1 <= j + 1 <= Ny
                    CUDA.@atomic rho[i + 1, j + 1] += w22; written += w22
                end
                clipped = _cuda_spectral_clipped(w11, w21, w12, w22, written, i, j, wx, wy)
                clipped > 0 && CUDA.@atomic dropped[1] += Float64(clipped)
            end
            return nothing
        end

        # Snapshot four coordinate arrays of one slice into preallocated buffers in a
        # single fused launch (used only for the one source a direction overwrites).
        function _cuda_spectral_snap4_kernel!(sx, spx, sy, spy, x, px, y, py, idx)
            t = (CUDA.blockIdx().x - 1) * CUDA.blockDim().x + CUDA.threadIdx().x
            t <= length(idx) || return nothing
            @inbounds begin
                p = idx[t]
                sx[t] = x[p]; spx[t] = px[p]; sy[t] = y[p]; spy[t] = py[p]
            end
            return nothing
        end

        # Transforms + field reconstruction from an already-deposited ws.rho. Uses 7
        # transforms per solve (down from 8) by reusing DST_x(philm) for the potential
        # and Ey. `ns` is the source-particle count for the unit-charge normalization.
        function _cuda_spectral_solve_from_rho!(ws::_SpectralCudaWS{T}, Phig, Exg, Eyg,
                                                a, b, ns) where {T}
            Nx, Ny = ws.Nx, ws.Ny
            _cuda_dst1!(ws.s2, ws, ws.rho)
            _cuda_dst2!(ws.s1, ws, ws.s2)
            invn = T(ns > 0 ? 1 / (a * b * ns) : 1 / (a * b))
            @. ws.s1 = -(ws.s1 * invn) * ws.G            # philm in s1
            scale = T(_SPECTRAL_FIELD_SCALE_GRID)

            # Ux = DST_x(philm) in s3, shared by the potential and Ey.
            _cuda_dst1!(ws.s3, ws, ws.s1)
            # Phig = DST_y(Ux). Factor 1/2: the 2D DST potential reconstruction carries
            # a factor 4 while each field component carries a factor 2 (see the CPU
            # _spectral_field_grid_potential! comment); keep phi = -grad^-1(E). The
            # final scale is folded into each transform's extract (no extra kernel).
            _cuda_dst2!(Phig, ws, ws.s3, T(0.5) * scale)
            # Ey = -scale * cosderiv_y(bm .* Ux)
            @. ws.s2 = ws.s3 * ws.bm
            _cuda_cosderiv2!(Eyg, ws, ws.s2, -scale)
            # Ex = -scale * cosderiv_x(al .* DST_y(philm))
            _cuda_dst2!(ws.s2, ws, ws.s1)
            @. ws.s2 = ws.al * ws.s2
            _cuda_cosderiv1!(Exg, ws, ws.s2, -scale)
            return nothing
        end

        # Deposit the source (contiguous snapshot arrays) drifted by `drift`, then
        # solve the field into (Phig, Exg, Eyg). Returns (hx, hy).
        function _cuda_spectral_potential_solve!(ws::_SpectralCudaWS{T}, Phig, Exg, Eyg,
                                                 sx, spx, sy, spy, drift, Lx, Ly) where {T}
            Nx, Ny = ws.Nx, ws.Ny
            a = 2Lx; b = 2Ly; hx = a / (Nx + 1); hy = b / (Ny + 1); ns = length(sx)
            _spectral_cuda_setbox!(ws, Float64(a), Float64(b))
            CUDA.fill!(ws.rho, 0)
            threads = 256
            # An empty source deposits nothing; it must not CRASH (2026-08-05_b
            # audit, U11-5). `blocks = cld(ns, threads)` is 0 at ns = 0 and CUDA
            # rejects the launch with "Grid dimensions CuDim3(0x0,0x1,0x1) are
            # not positive", while the `ns > 0 ? ... : ...` normalisation below
            # reads as a guarantee that this case is handled -- the CPU twin
            # genuinely handles it and the CUDA side copied the ternary without
            # the branch it belongs to. Only the LAUNCH is skipped: `rho` has
            # just been zeroed, and the transforms of a zero source give the
            # zero field, which is the right answer. Returning early instead
            # would leave the field arrays holding the previous call's values.
            # Unreachable through `collide!` today because both entry points
            # skip empty slices, so this closes a latent trap.
            ns > 0 &&
            CUDA.@cuda threads=threads blocks=cld(ns, threads) _cuda_spectral_deposit_drift_kernel!(
                ws.rho, sx, spx, sy, spy, T(drift), T(Lx), T(Ly), T(hx), T(hy), Nx, Ny, ws.dropped)
            _cuda_spectral_solve_from_rho!(ws, Phig, Exg, Eyg, a, b, ns)
            return T(hx), T(hy)
        end

        # Same, reading the source from the beam rep via slice indices `idx`.
        function _cuda_spectral_potential_solve_idx!(ws::_SpectralCudaWS{T}, Phig, Exg, Eyg,
                                                     x, px, y, py, idx, drift, Lx, Ly) where {T}
            Nx, Ny = ws.Nx, ws.Ny
            a = 2Lx; b = 2Ly; hx = a / (Nx + 1); hy = b / (Ny + 1); ns = length(idx)
            _spectral_cuda_setbox!(ws, Float64(a), Float64(b))
            CUDA.fill!(ws.rho, 0)
            threads = 256
            # An empty source deposits nothing; it must not CRASH (2026-08-05_b
            # audit, U11-5). `blocks = cld(ns, threads)` is 0 at ns = 0 and CUDA
            # rejects the launch with "Grid dimensions CuDim3(0x0,0x1,0x1) are
            # not positive", while the `ns > 0 ? ... : ...` normalisation below
            # reads as a guarantee that this case is handled -- the CPU twin
            # genuinely handles it and the CUDA side copied the ternary without
            # the branch it belongs to. Only the LAUNCH is skipped: `rho` has
            # just been zeroed, and the transforms of a zero source give the
            # zero field, which is the right answer. Returning early instead
            # would leave the field arrays holding the previous call's values.
            # Unreachable through `collide!` today because both entry points
            # skip empty slices, so this closes a latent trap.
            ns > 0 &&
            CUDA.@cuda threads=threads blocks=cld(ns, threads) _cuda_spectral_deposit_idx_kernel!(
                ws.rho, x, px, y, py, idx, T(drift), T(Lx), T(Ly), T(hx), T(hy), Nx, Ny, ws.dropped)
            _cuda_spectral_solve_from_rho!(ws, Phig, Exg, Eyg, a, b, ns)
            return T(hx), T(hy)
        end

        # --- collide! entry points --------------------------------------------
        function collide!(solver::SpectralPoissonSolver, beam1::Beam, beam2::Beam, ::Type{CUDABackend})
            # In the beams' numeric type (`_resolve_solver_type`, the owner's rule of 2026-12-07):
            # an untyped solver rebuilt in it, a typed one of another type refused by name.
            _solver_in_beams_type(solver, beam1, beam2) ||
                return collide!(_resolve_solver_type(solver, beam1, beam2, "collide!"), beam1, beam2, CUDABackend)
            return _cuda_spectral_collide!(solver, beam1, beam2, nothing)
        end
        function collide!(solver::SpectralPoissonSolver, beam1::Beam, beam2::Beam, ::Type{CUDABackend}, ctx::Nothing)
            # In the beams' numeric type (`_resolve_solver_type`, the owner's rule of 2026-12-07):
            # an untyped solver rebuilt in it, a typed one of another type refused by name.
            _solver_in_beams_type(solver, beam1, beam2) ||
                return collide!(_resolve_solver_type(solver, beam1, beam2, "collide!"), beam1, beam2, CUDABackend, ctx)
            return _cuda_spectral_collide!(solver, beam1, beam2, ctx)
        end
        function collide!(solver::SpectralPoissonSolver, beam1::Beam, beam2::Beam, ::Type{CUDABackend}, ctx::TrackingContext)
            # In the beams' numeric type (`_resolve_solver_type`, the owner's rule of 2026-12-07):
            # an untyped solver rebuilt in it, a typed one of another type refused by name.
            _solver_in_beams_type(solver, beam1, beam2) ||
                return collide!(_resolve_solver_type(solver, beam1, beam2, "collide!"), beam1, beam2, CUDABackend, ctx)
            return _cuda_spectral_collide!(solver, beam1, beam2, ctx)
        end

        function _cuda_spectral_collide!(solver::SpectralPoissonSolver, beam1::Beam, beam2::Beam, ctx=nothing)
            # The route from the one route source (`_cuda_route`, gaussian_pic.jl):
            # the 6D map walks the collision order, the transverse-only map is
            # order-free (plan step 4's review, lead R2-2: this branch had kept
            # its own copy of the rule).
            return _cuda_route(solver).batch_mode === :sequential ?
                _cuda_spectral_collide_longitudinal!(solver, beam1, beam2, ctx) :
                _cuda_spectral_collide_transverse!(solver, beam1, beam2, ctx)
        end

        function _cuda_spectral_collide_transverse!(solver::SpectralPoissonSolver, beam1::Beam, beam2::Beam, ctx=nothing)
            solver.method === :grid || throw(ArgumentError(
                "CUDA SpectralPoissonSolver supports method=:grid only; got $(repr(solver.method))"))
            slices1 = _cuda_longitudinal_slices(beam1.rep, solver.slicing1)
            slices2 = _cuda_longitudinal_slices(beam2.rep, solver.slicing2)
            # In the beams' type, the CPU twin's rule (`_collide_kick_scales`).
            kbb1, kbb2 = _collide_kick_scales(solver, beam1, beam2)
            klum = _spectral_luminosity_scale(solver, beam1, beam2, slices1, slices2)
            compute_luminosity = _spectral_compute_luminosity(solver, ctx)
            lnx, lny = solver.grid
            T = eltype(beam1.rep.x)
            r1 = beam1.rep; r2 = beam2.rep
            Nx, Ny = solver.grid
            W = _solver_field_workspace_type(solver, CUDABackend, T)   # the receipt's field_workspace_type
            lease = _acquire_spectral_cuda_ws(W, Nx, Ny)
            ws = lease.workspace::_SpectralCudaWS
            try
                Lx, Ly = _cuda_spectral_box(solver, r1, r2)
                n1 = length(slices1.indices); n2 = length(slices2.indices)
                threads = 256
                luminosity = zero(T)
                CUDA.fill!(ws.dropped, 0.0)
                ndep = 0
                # Order-free, as on the CPU twin: there is no schedule to
                # choose, and the receipt records that (2026-09-04), in the one
                # shape every route builds (F-39): one rank, no exchange, no loop.
                _record_execution!(:spectral_pair_schedule, CUDABackend,
                                   _spectral_pair_schedule_receipt(
                                       batch_mode=:order_free, requested=solver.batch_mode,
                                       pairs=n1 * n2, batches=0, widest_batch=0,
                                       ranks=_mp_nranks(), exchange=:none, schedule=:none))
                # R12 hoist (CPU twin in `_spectral_collide_transverse!`): the
                # mesh depends only on the source slice, and this path never
                # mutates x/y, so gather each slice's coordinates and solve its
                # field ONCE -- n1+n2 gathers and solves where the pair loop
                # used to do 2*n1*n2. The pair loop below scatters the stored
                # meshes in the unchanged pair order, so the kick accumulation
                # is unchanged term for term (deposit atomics keep CUDA runs
                # reproducible only to roundoff, as before).
                xs1 = Vector{typeof(r1.x)}(undef, n1); ys1 = Vector{typeof(r1.y)}(undef, n1)
                xs2 = Vector{typeof(r2.x)}(undef, n2); ys2 = Vector{typeof(r2.y)}(undef, n2)
                Ex1 = Vector{typeof(ws.rho)}(undef, n1); Ey1 = Vector{typeof(ws.rho)}(undef, n1)
                Ex2 = Vector{typeof(ws.rho)}(undef, n2); Ey2 = Vector{typeof(ws.rho)}(undef, n2)
                for i in 1:n1
                    sdx = slices1.indices[i]; length(sdx) == 0 && continue
                    xs1[i] = r1.x[sdx]; ys1[i] = r1.y[sdx]
                    Ex1[i], Ey1[i], _, _ = _cuda_spectral_field!(ws, xs1[i], ys1[i], Lx, Ly)
                    ndep += length(sdx)
                end
                for j in 1:n2
                    sdx = slices2.indices[j]; length(sdx) == 0 && continue
                    xs2[j] = r2.x[sdx]; ys2[j] = r2.y[sdx]
                    Ex2[j], Ey2[j], _, _ = _cuda_spectral_field!(ws, xs2[j], ys2[j], Lx, Ly)
                    ndep += length(sdx)
                end
                W = eltype(ws.rho)
                hx = W(2Lx / (Nx + 1)); hy = W(2Ly / (Ny + 1))
                for (_, i, j) in _slice_collision_order(slices1, slices2)
                    idx1 = slices1.indices[i]; idx2 = slices2.indices[j]
                    (length(idx1) == 0 || length(idx2) == 0) && continue
                    # beam1 -> beam2
                    a1 = T(slices1.weight[i] * kbb2)
                    CUDA.@cuda threads=threads blocks=cld(length(idx2), threads) _cuda_spectral_interp_scatter_kernel!(
                        r2.px, r2.py, idx2, Ex1[i], Ey1[i], xs2[j], ys2[j],
                        T(Lx), T(Ly), hx, hy, Nx, Ny, a1)
                    # beam2 -> beam1
                    a2 = T(slices2.weight[j] * kbb1)
                    CUDA.@cuda threads=threads blocks=cld(length(idx1), threads) _cuda_spectral_interp_scatter_kernel!(
                        r1.px, r1.py, idx1, Ex2[j], Ey2[j], xs1[i], ys1[i],
                        T(Lx), T(Ly), hx, hy, Nx, Ny, a2)
                    if compute_luminosity
                        luminosity += _cuda_spectral_luminosity_pair(
                            solver, ws, xs1[i], ys1[i], xs2[j], ys2[j], klum, lnx, lny)
                        # NOT added to `ndep`: the luminosity grid covers its
                        # own extrema, so these deposits cannot clip and only
                        # dilute the reported fraction (U11-2).
                        nothing
                    end
                end
                _cuda_spectral_deposit_tripwire_flush!(ws, ndep, Lx, Ly)
                return compute_luminosity ? luminosity : T(NaN)
            finally
                _release_spectral_cuda_ws!(lease)
            end
        end


        function _cuda_spectral_collision_direction_6d!(
                solver::SpectralPoissonSolver, ws::_SpectralCudaWS{T},
                sx, spx, sy, spy, field_rep, field_idx,
                param_source, param_field, kbb_slice, Lx, Ly) where {T}
            sL = T(0.5) * (T(param_source.center) - T(param_field.lb))
            sR = T(0.5) * (T(param_source.center) - T(param_field.rb))
            hx, hy = _cuda_spectral_potential_solve!(
                ws, ws.PhigL, ws.ExgL, ws.EygL, sx, spx, sy, spy, sL, Lx, Ly)
            _cuda_spectral_potential_solve!(
                ws, ws.PhigR, ws.ExgR, ws.EygR, sx, spx, sy, spy, sR, Lx, Ly)
            Nx, Ny = solver.grid
            threads = 256
            CUDA.@cuda threads=threads blocks=cld(length(field_idx), threads) _cuda_spectral_interp_scatter_6d_kernel!(
                field_rep.x, field_rep.px, field_rep.y, field_rep.py, field_rep.z, field_rep.pz,
                field_idx, ws.PhigL, ws.ExgL, ws.EygL, ws.PhigR, ws.ExgR, ws.EygR,
                T(param_source.center), T(param_field.lb), T(param_field.rb),
                T(Lx), T(Ly), hx, hy, Nx, Ny, T(kbb_slice))
            return nothing
        end

        # Same directed interaction, but the source is read from the beam rep via
        # `source_idx` (no gather); the field is kicked in place via `field_idx`.
        function _cuda_spectral_collision_direction_6d_idx!(
                solver::SpectralPoissonSolver, ws::_SpectralCudaWS{T},
                source_rep, source_idx, field_rep, field_idx,
                param_source, param_field, kbb_slice, Lx, Ly) where {T}
            sL = T(0.5) * (T(param_source.center) - T(param_field.lb))
            sR = T(0.5) * (T(param_source.center) - T(param_field.rb))
            hx, hy = _cuda_spectral_potential_solve_idx!(
                ws, ws.PhigL, ws.ExgL, ws.EygL,
                source_rep.x, source_rep.px, source_rep.y, source_rep.py, source_idx, sL, Lx, Ly)
            _cuda_spectral_potential_solve_idx!(
                ws, ws.PhigR, ws.ExgR, ws.EygR,
                source_rep.x, source_rep.px, source_rep.y, source_rep.py, source_idx, sR, Lx, Ly)
            Nx, Ny = solver.grid
            threads = 256
            CUDA.@cuda threads=threads blocks=cld(length(field_idx), threads) _cuda_spectral_interp_scatter_6d_kernel!(
                field_rep.x, field_rep.px, field_rep.y, field_rep.py, field_rep.z, field_rep.pz,
                field_idx, ws.PhigL, ws.ExgL, ws.EygL, ws.PhigR, ws.ExgR, ws.EygR,
                T(param_source.center), T(param_field.lb), T(param_field.rb),
                T(Lx), T(Ly), hx, hy, Nx, Ny, T(kbb_slice))
            return nothing
        end

        # Midpoint density-overlap luminosity into preallocated ws.qlum1/qlum2, with
        # the midpoint drift folded into the deposit. Source 1 is read from the rep via
        # `idx1`; source 2 from the contiguous snapshot arrays sx2..spy2 (length n2).
        function _cuda_spectral_luminosity_idx_snap!(solver::SpectralPoissonSolver,
                                                     ws::_SpectralCudaWS{TWS},
                                                     rep1, idx1, center1,
                                                     sx2, spx2, sy2, spy2, n2, center2,
                                                     klum, nx, ny) where {TWS}
            # The COORDINATE type, not the workspace type (2026-08-05_b audit,
            # U11-4). `field_precision = :single` is documented as selecting "the
            # CUDA field-solve precision", and taking `T` from the workspace made
            # it reach past the field solve into the 6D LUMINOSITY: the drifts
            # s1/s2, the extents, hx/hy, the accumulators and the final
            # `lum * klum / (hx*hy)` all became Float32. The transverse twin
            # `_cuda_spectral_luminosity_pair` sets `T = eltype(x1)` and stays
            # Float64 under the same option, so the two paths disagreed about
            # what the option means, and only the 6D one silently downgraded a
            # reported observable.
            T = eltype(rep1.x)
            s1 = T(0.5) * (T(center1) - T(center2))
            s2 = T(0.5) * (T(center2) - T(center1))
            v2x = @view sx2[1:n2]; v2px = @view spx2[1:n2]
            v2y = @view sy2[1:n2]; v2py = @view spy2[1:n2]
            # Drifted extrema. Beam 1 reduces over its index vector with the drift/gather
            # applied inside (no materialized array); beam 2's drift is broadcast
            # ONCE per plane into the workspace's pooled `snapdx`/`snapdy` and
            # reduced there. This used to broadcast `v2x .+ v2px .* s2` and its
            # three siblings into four fresh temporaries per pair (F-40); the
            # broadcast is the same expression and the reductions run over the
            # same values in the same shape, so the extrema are the same bits.
            x1 = rep1.x; px1 = rep1.px; y1 = rep1.y; py1 = rep1.py
            d1x(p) = x1[p] + px1[p] * s1
            d1y(p) = y1[p] + py1[p] * s1
            # The drift's result type: the snapshot's element type promoted by
            # the coordinate-typed `s2`, which is what the four temporaries were.
            dx, dy = _cuda_spectral_drift_buffers!(ws, promote_type(TWS, T), n2)
            v2dx = @view dx[1:n2]; v2dy = @view dy[1:n2]
            v2dx .= v2x .+ v2px .* s2
            v2dy .= v2y .+ v2py .* s2
            xmin = min(minimum(d1x, idx1), minimum(v2dx))
            xmax = max(maximum(d1x, idx1), maximum(v2dx))
            ymin = min(minimum(d1y, idx1), minimum(v2dy))
            ymax = max(maximum(d1y, idx1), maximum(v2dy))
            width, height = _spectral_luminosity_extents(
                solver, xmax - xmin, ymax - ymin, T)
            mesh = _spectral_luminosity_mesh(T, xmin, ymin, width, height, nx, ny)
            xmin = mesh.xmin; ymin = mesh.ymin; hx = mesh.hx; hy = mesh.hy
            CUDA.fill!(ws.qlum1, 0); CUDA.fill!(ws.qlum2, 0)
            threads = 256
            CUDA.@cuda threads=threads blocks=cld(length(idx1), threads) _cuda_spectral_deposit_idx_kernel!(
                ws.qlum1, x1, px1, y1, py1, idx1, T(s1), T(-xmin + hx), T(-ymin + hy), T(hx), T(hy), nx, ny, ws.dropped)
            CUDA.@cuda threads=threads blocks=cld(n2, threads) _cuda_spectral_deposit_drift_kernel!(
                ws.qlum2, v2x, v2px, v2y, v2py, T(s2), T(-xmin + hx), T(-ymin + hy), T(hx), T(hy), nx, ny, ws.dropped)
            lum = dot(vec(ws.qlum1), vec(ws.qlum2))
            return lum * T(klum) / (hx * hy)
        end

        function _cuda_spectral_collide_longitudinal!(solver::SpectralPoissonSolver, beam1::Beam, beam2::Beam, ctx=nothing)
            solver.method === :grid || throw(ArgumentError(
                "CUDA SpectralPoissonSolver supports method=:grid only; got $(repr(solver.method))"))
            slices1 = _cuda_longitudinal_slices(beam1.rep, solver.slicing1)
            slices2 = _cuda_longitudinal_slices(beam2.rep, solver.slicing2)
            # In the beams' type, the CPU twin's rule (`_collide_kick_scales`).
            kbb1, kbb2 = _collide_kick_scales(solver, beam1, beam2)
            klum = _spectral_luminosity_scale(solver, beam1, beam2, slices1, slices2)
            compute_luminosity = _spectral_compute_luminosity(solver, ctx)
            lnx, lny = solver.grid
            T = eltype(beam1.rep.x)
            r1 = beam1.rep; r2 = beam2.rep
            Nx, Ny = solver.grid
            W = _solver_field_workspace_type(solver, CUDABackend, T)   # the receipt's field_workspace_type
            lease = _acquire_spectral_cuda_ws(W, Nx, Ny)
            ws = lease.workspace::_SpectralCudaWS
            try
                Lx, Ly = _cuda_spectral_box_drifted(solver, r1, r2)
                luminosity = zero(T)
                CUDA.fill!(ws.dropped, 0.0)
                ndep = 0
                # The device has ONE schedule: each pair's left/right planes go
                # through this one workspace and there is no batched field
                # solve here, which is why the schema declares `batch_mode`
                # CPU-only. The receipt still records what ran, so a request
                # is visible rather than dropped (2026-09-04).
                _record_execution!(:spectral_pair_schedule, CUDABackend,
                                   _spectral_pair_schedule_receipt(
                                       batch_mode=:sequential, requested=solver.batch_mode,
                                       pairs=length(slices1.indices) * length(slices2.indices),
                                       batches=0, widest_batch=0,
                                       ranks=_mp_nranks(), exchange=:none, schedule=:none))
                for (_, i, j) in _slice_collision_order(slices1, slices2)
                    idx1 = slices1.indices[i]; idx2 = slices2.indices[j]
                    (length(idx1) == 0 || length(idx2) == 0) && continue
                    param1 = (weight=slices1.weight[i],
                              lb=slices1.boundary[i],
                              center=slices1.center[i],
                              rb=slices1.boundary[i + 1])
                    param2 = (weight=slices2.weight[j],
                              lb=slices2.boundary[j],
                              center=slices2.center[j],
                              rb=slices2.boundary[j + 1])
                    # Work through slice indices like the PIC indexed-wavefront
                    # path: no compact gather. Beam2 is snapshotted because
                    # direction 1 modifies it before direction 2 reads it.
                    n2 = length(idx2)
                    _cuda_spectral_ensure_snap!(ws, n2)
                    CUDA.@cuda threads=256 blocks=cld(n2, 256) _cuda_spectral_snap4_kernel!(
                        ws.snapx, ws.snappx, ws.snapy, ws.snappy,
                        r2.x, r2.px, r2.y, r2.py, idx2)
                    _cuda_spectral_collision_direction_6d_idx!(
                        solver, ws, r1, idx1, r2, idx2, param1, param2,
                        slices1.weight[i] * kbb2, Lx, Ly)
                    ndep += 2 * length(idx1)          # L and R plane solves
                    if compute_luminosity
                        luminosity +=
                            _cuda_spectral_luminosity_idx_snap!(
                                solver, ws, r1, idx1, param1.center,
                                ws.snapx, ws.snappx, ws.snapy, ws.snappy,
                                n2, param2.center, klum, lnx, lny)
                        # NOT added to `ndep`, as on the transverse route
                        # (U11-2): the luminosity mesh covers both slices'
                        # drifted extrema, so these deposits cannot clip and
                        # only diluted the fraction -- and made it depend on
                        # the luminosity schedule: the same 298.876726 units
                        # of dropped charge read nsource 3072 / 9.73e-02 on a
                        # turn with luminosity and 2048 / 1.46e-01 on a turn
                        # without (2026-10-18 audit, F-5).
                    end
                    v2x = @view ws.snapx[1:n2]
                    v2px = @view ws.snappx[1:n2]
                    v2y = @view ws.snapy[1:n2]
                    v2py = @view ws.snappy[1:n2]
                    _cuda_spectral_collision_direction_6d!(
                        solver, ws, v2x, v2px, v2y, v2py,
                        r1, idx1, param2, param1,
                        slices2.weight[j] * kbb1, Lx, Ly)
                    ndep += 2 * n2
                end
                _cuda_spectral_deposit_tripwire_flush!(ws, ndep, Lx, Ly)
                return compute_luminosity ? luminosity : T(NaN)
            finally
                _release_spectral_cuda_ws!(lease)
            end
        end

        """
        Device masked rms/extremum for the Dirichlet box.

        The CPU twins are `_masked_rms` / `_masked_ext` in `spectral.jl`, and their
        docstring states the reason they exist: the box is built from **whole
        coordinate arrays** rather than from slice membership, so the live mask that
        slicing applies for free does not reach here and has to be explicit. The
        CUDA re-implementation was written without it and reduced unconditionally.

        Measured divergence under `allow_lost_particles()` with four dead particles
        parked at `|x| = 1e-1`: CPU half-width 1.5894818e-3, CUDA 1.5920522e-1 — a
        factor of **100**. Every slice pair then sees a different mesh, so every
        kick differs. `flags === nothing` restores the plain reduction, NaN
        propagation included, so the box still comes out non-finite and trips the
        chokepoint when `allow_lost_particles` is off.

        Uses the same `ifelse.` masking idiom as `_cuda_live_z_stats` in
        `pic_cuda.jl`: a dead entry contributes the reduction's neutral element, so
        a NaN it carries can never reach the accumulator.
        """
        function _cuda_masked_ext(v, flags)
            T = eltype(v)
            flags === nothing && return maximum(abs, v)
            e = T(maximum(ifelse.(flags, abs.(v), T(-Inf))))
            return isfinite(e) ? e : T(NaN)
        end

        function _cuda_masked_rms(v, flags)
            T = eltype(v)
            # The CPU's canonical lane fold, on the device (N5; see
            # `_masked_rms`): lane kernels with the CONSTANT stride, lane
            # sums folded serially on the host — bit-identical to the CPU by
            # construction, replacing the tree reductions (and their n-sized
            # ifelse temporaries) that moved the spectral box at ulps.
            n = flags === nothing ? length(v) : Int(sum(flags))
            n == 0 && return T(NaN)
            lane_sums = CUDA.CuArray{T}(undef, _SLICE_FOLD_LANES)
            launch = _cuda_lane_launch()
            CUDA.@cuda threads=launch.threads blocks=launch.blocks _cuda_lane_z_moment_kernel!(
                lane_sums, v, flags, zero(T), Val(1))
            m = _cuda_lane_fold(lane_sums) / n
            CUDA.@cuda threads=launch.threads blocks=launch.blocks _cuda_lane_z_moment_kernel!(
                lane_sums, v, flags, m, Val(2))
            s2 = _cuda_lane_fold(lane_sums)
            return sqrt(s2 / n)
        end

        function _cuda_spectral_box(solver::SpectralPoissonSolver, r1, r2)
            f1 = _cuda_live_flags(r1, active_live_mask())
            f2 = _cuda_live_flags(r2, active_live_mask())
            rms(v, f) = _cuda_masked_rms(v, f)
            ext(v, f) = _cuda_masked_ext(v, f)
            d = solver.domain_factor
            smax = max(rms(r1.x, f1), rms(r2.x, f2), rms(r1.y, f1), rms(r2.y, f2))
            emax = max(ext(r1.x, f1), ext(r2.x, f2), ext(r1.y, f1), ext(r2.y, f2))
            L = max(d * smax, 1.05 * emax)
            if !isfinite(L)
                all(isfinite, (ext(r1.x, f1), ext(r1.y, f1))) ||
                    _nonfinite_coordinate_error(:beam, (x=r1.x, y=r1.y);
                                                context="spectral Dirichlet box, beam 1")
                _spectral_domain_overflow_check(d, smax, emax, "CUDA spectral Dirichlet box")   # F-38
                _nonfinite_coordinate_error(:beam, (x=r2.x, y=r2.y);
                                            context="spectral Dirichlet box, beam 2")
            end
            L = max(L, typeof(L)(solver.min_domain_halfwidth))
            L > zero(L) || throw(ArgumentError(
                "CUDA spectral Dirichlet box has zero half-width. Supply a positive " *
                "min_domain_halfwidth in particle-coordinate length units for a " *
                "beam collapsed at the origin."))
            return L, L
        end

        # 6D box: must contain the DRIFTED source extremes (see the CPU
        # _spectral_box_drifted comment); out-of-box particles are dropped.
        function _cuda_spectral_box_drifted(solver::SpectralPoissonSolver, r1, r2)
            # Same live-mask omission as `_cuda_spectral_box`; see its docstring.
            f1 = _cuda_live_flags(r1, active_live_mask())
            f2 = _cuda_live_flags(r2, active_live_mask())
            rms(v, f) = _cuda_masked_rms(v, f)
            ext(v, f) = _cuda_masked_ext(v, f)
            d = solver.domain_factor
            sdrift = (ext(r1.z, f1) + ext(r2.z, f2)) / 2
            extd(w, pw, f) = ext(w, f) + sdrift * ext(pw, f)
            smax = max(rms(r1.x, f1), rms(r2.x, f2), rms(r1.y, f1), rms(r2.y, f2))
            emax = max(extd(r1.x, r1.px, f1), extd(r2.x, r2.px, f2),
                       extd(r1.y, r1.py, f1), extd(r2.y, r2.py, f2))
            L = max(d * smax, 1.05 * emax)
            if !isfinite(L)
                all(isfinite, (extd(r1.x, r1.px, f1), extd(r1.y, r1.py, f1), ext(r1.z, f1))) ||
                    _nonfinite_coordinate_error(:beam,
                        (x=r1.x, px=r1.px, y=r1.y, py=r1.py, z=r1.z);
                        context="spectral drifted Dirichlet box, beam 1")
                _spectral_domain_overflow_check(d, smax, emax, "CUDA spectral drifted Dirichlet box")   # F-38
                _nonfinite_coordinate_error(:beam,
                    (x=r2.x, px=r2.px, y=r2.y, py=r2.py, z=r2.z);
                    context="spectral drifted Dirichlet box, beam 2")
            end
            L = max(L, typeof(L)(solver.min_domain_halfwidth))
            L > zero(L) || throw(ArgumentError(
                "CUDA spectral drifted Dirichlet box has zero half-width. Supply " *
                "a positive min_domain_halfwidth in particle-coordinate length " *
                "units for a beam collapsed at the origin."))
            return L, L
        end

        # Density-overlap luminosity on a shared grid (matches the CPU convention).
        # The deposits land in the workspace's pooled coordinate-typed grids
        # (`_cuda_spectral_lum_grids!`) and the overlap is a two-array
        # `mapreduce`: this used to allocate two fresh grids and their product
        # per slice pair -- 22.1 MiB of a 25.2 MiB collide at 40,000 particles
        # and 15 slices (2026-10-18 audit, F-40; fix batch 4b). `mapreduce(*, +,
        # q1, q2)` reduces the broadcasted products in the same shape and order
        # `sum(q1 .* q2)` reduced the materialized ones, so the luminosity is
        # the same bits (pinned against the unfixed tree). The luminosity box
        # covers its own extrema by construction, so its deposits add nothing to
        # `ws.dropped`, the tripwire accumulator they are handed.
        function _cuda_spectral_luminosity_pair(solver::SpectralPoissonSolver,
                                                ws::_SpectralCudaWS, x1, y1, x2, y2,
                                                klum, nx, ny)
            T = eltype(x1)
            xmin = min(minimum(x1), minimum(x2)); xmax = max(maximum(x1), maximum(x2))
            ymin = min(minimum(y1), minimum(y2)); ymax = max(maximum(y1), maximum(y2))
            width, height = _spectral_luminosity_extents(
                solver, xmax - xmin, ymax - ymin, T)
            mesh = _spectral_luminosity_mesh(T, xmin, ymin, width, height, nx, ny)
            xmin = mesh.xmin; ymin = mesh.ymin; hx = mesh.hx; hy = mesh.hy
            q1, q2 = _cuda_spectral_lum_grids!(ws, T, Int(nx), Int(ny))
            threads = 256
            CUDA.@cuda threads=threads blocks=cld(length(x1), threads) _cuda_spectral_deposit_kernel!(
                q1, x1, y1, T(-xmin + hx), T(-ymin + hy), hx, hy, nx, ny, ws.dropped)
            CUDA.@cuda threads=threads blocks=cld(length(x2), threads) _cuda_spectral_deposit_kernel!(
                q2, x2, y2, T(-xmin + hx), T(-ymin + hy), hx, hy, nx, ny, ws.dropped)
            lum = mapreduce(*, +, q1, q2)
            return lum * T(klum) / (hx * hy)
        end

    end  # @eval
end  # if _HAS_CUDA
