# The slice-aligned collide (multi-process step 4d). Design and the review
# it went through: docs/design/multi_process_policy.md, "Step 4d".
#
# For one collide the live particles of each beam are laid out by slice,
# slice-aligned, so a slice lives on a contiguous GROUP of ranks and no rank
# holds parts of two slices (below `P <= nslices` a rank holds whole slices).
# Every pair of slices is then a conversation between two small groups and a
# few owners, point-to-point, and nothing a pair does waits on a rank outside
# it. The particles migrate in at the entry and back at the exit; outside the
# collide the chunk-aligned home layout is untouched.
#
# At one rank every message is to oneself (the seam's self-delivery), one
# group holds every slice with its members in home order, and the deposit,
# the solve and the luminosity are the undivided collide's operations on the
# same numbers, in the same order and in the same type: that run is the CPU
# collide bit for bit, on Float64 and on Float32 beams, whatever type the
# solver states its KICK scales in. Both collides work in the beams' type with
# the kick scales converted to it (`_collide_kick_scales`; the owner's answer 3
# of 2026-12-07). Until then an EXPLICIT Float64 scale promoted the undivided
# collide's working type to Float64 for Float32 beams; the migrated buffers
# here held that type while the undivided collide rounded each slice back to
# Float32 after every pair, and the two agreed only at the Float32 class (at
# most 3.1e-7 of a coordinate's largest magnitude, plan step 5b).
#
# The LUMINOSITY scale is not converted (plan step 6, review lead R2-1): the
# undivided collide overlaps in the promote of the beams' type with the scale's
# (`_pic_luminosity_type`), this protocol's deposits and overlap in the working
# type (`_pic_sliced_overlap`), as before answer 3. So on Float32 beams under a
# STATED Float64 `luminosity_scale` the one-rank luminosity is this protocol's
# Float32 overlap, not the undivided collide's Float64 one: DECLARED at 1e-6
# relative, measured (plan step 6; 256 + 192 and 4096 + 3072 particles, grid
# 16, 3 slices, 2 turns, seeds 4242, 7, 11) at most 2.3e-7 for PIC and 1.1e-7
# for Gaussian-PIC (4.1e-8 and 1.0e-7 on the suite's fixture), the coordinates
# bit for bit; the Float32 and derived spellings are bit for bit throughout.
# The suite holds both ("A one-rank slice-aligned task of Float32 beams is the
# CPU policy's run bit for bit for PIC and Gaussian-PIC (its luminosity at the
# Float32 class under a stated Float64 luminosity scale), and agrees at the
# Float32 class for the spectral 6D map").

"""
    _PICSlicedLayout

Where every slice of one beam lives for this collide: `counts[s]` the global
live members of slice `s`, `groups[s]` the 0-based ranks holding it (a
contiguous range, empty for an empty slice), `parts[s][k]` the positions
within the slice -- in the beam's global member order -- that the `k`-th
rank of the group holds. Derived on every rank from the counts alone.
"""
struct _PICSlicedLayout
    counts::Vector{Int}
    groups::Vector{UnitRange{Int}}
    parts::Vector{Vector{UnitRange{Int}}}
end

"""
The slice-aligned cut. With `P <= nslices` whole slices go to ranks by their
midpoint in the cumulative count; with `P > nslices` each non-empty slice
gets a share of ranks proportional to its count (largest remainder, never
more ranks than members), and its members are split evenly among them.
"""
function _pic_sliced_layout(counts::Vector{Int}, P::Int)
    ns = length(counts)
    N = sum(counts)
    groups = [1:0 for _ in 1:ns]
    parts = [UnitRange{Int}[] for _ in 1:ns]
    N == 0 && return _PICSlicedLayout(counts, groups, parts)
    if P <= ns
        C = 0
        for s in 1:ns
            n = counts[s]
            if n > 0
                r = min(P - 1, floor(Int, (C + n / 2) / (N / P)))
                groups[s] = r:r
                parts[s] = [1:n]
            end
            C += n
        end
        return _PICSlicedLayout(counts, groups, parts)
    end
    g = zeros(Int, ns)
    frac = fill(-1.0, ns)
    for s in 1:ns
        counts[s] == 0 && continue
        q = P * counts[s] / N
        g[s] = min(counts[s], max(1, floor(Int, q)))
        frac[s] = q - floor(q)
    end
    total = sum(g)
    while total < P
        s = 0
        for t in 1:ns
            counts[t] == 0 && continue
            g[t] < counts[t] || continue
            (s == 0 || frac[t] > frac[s]) && (s = t)
        end
        s == 0 && break            # every slice already has as many ranks as members
        g[s] += 1
        frac[s] = -1.0
        total += 1
    end
    while total > P
        s = 0
        for t in 1:ns
            g[t] > 1 || continue
            (s == 0 || g[t] > g[s]) && (s = t)
        end
        s == 0 && break
        g[s] -= 1
        total -= 1
    end
    r0 = 0
    for s in 1:ns
        g[s] == 0 && continue
        groups[s] = r0:(r0 + g[s] - 1)
        parts[s] = [let (lo, hi) = _chunk_bounds(counts[s], g[s], k); lo:hi; end for k in 1:g[s]]
        r0 += g[s]
    end
    return _PICSlicedLayout(counts, groups, parts)
end

"""The rank holding position `pos` of slice `s`."""
function _pic_sliced_rank(layout::_PICSlicedLayout, s::Int, pos::Int)
    group = layout.groups[s]
    for (k, part) in enumerate(layout.parts[s])
        pos in part && return group[k]
    end
    error("position $(pos) of slice $(s) is outside every part of its group")
end

"""The slices this rank holds, with the part index of each."""
function _pic_sliced_mine(layout::_PICSlicedLayout, rank::Int)
    mine = Tuple{Int,Int}[]
    for s in eachindex(layout.groups)
        group = layout.groups[s]
        rank in group && push!(mine, (s, rank - first(group) + 1))
    end
    return mine
end

"""
    _PICSlicedBeam{T}

One beam on this rank for the collide: the slices it holds (`slices`, in
slice order, each `(s, part)`), their coordinates (`states[s]`, six vectors
in the beam's global member order), and what the return migration needs --
the received columns' order by slice (`bucket`), where each slice's bucket
starts (`starts`), the columns' senders (`senders`), and, for the home side,
the home index of every column it packed (`home`) with the order it sent
them in (`order`).
"""
struct _PICSlicedBeam{T}
    layout::_PICSlicedLayout
    slices::Vector{Tuple{Int,Int}}
    states::Dict{Int,NamedTuple{(:x, :px, :y, :py, :z, :pz),NTuple{6,Vector{T}}}}
    bucket::Vector{Int}
    starts::Dict{Int,Int}
    senders::Vector{Int}
    home::Vector{Int}
    order::Vector{Int}
    migrated_out::Int
    migrated_in::Int
end

"""
The migration's buffers, one set per beam, kept across collides in the run's
cache. Every one of them is sized by this rank's particle count or by the
columns it receives, both of which barely move from turn to turn, so
rebuilding them per collide was pure garbage -- measured as the largest
remaining source after the planes were pooled.
"""
mutable struct _PICMigrationScratch{T}
    cols::Vector{T}
    out::Vector{T}
    dest::Vector{Int}
    home::Vector{Int}
    order::Vector{Int}
    slice_of::Vector{Int}
    beam_of::Vector{Int}
    key::Vector{Int}
    bucket::Vector{Int}
    beam_home::Vector{Int}
    senders::Vector{Int}
    counts::Matrix{Float64}
    states::Dict{Int,NamedTuple{(:x, :px, :y, :py, :z, :pz),NTuple{6,Vector{T}}}}
    # This beam's bucket (the columns it received, slice-major) and the
    # histogram of the pair migration's two stable key sorts. Both were
    # allocated per collide -- the bucket `push!`-grown from `Int[]`, and the
    # sorts were `sortperm!(...; alg=MergeSort)`, whose n/2-Int scratch is
    # allocated per call (MergeSort is a legacy-interface algorithm in Julia
    # 1.12 and the `scratch` keyword does not reach it; measured: one Int per
    # column survived with the keyword) -- 1.17 MB per collide at 20,000
    # particles per beam and 4.80 MB at 80,000, 72 % of it the two buckets,
    # against the intent stated above (2026-10-18 audit, F-32; fix batch 4b).
    # The keys are small integers (the destination rank, then the beam-major
    # slice), so `_pic_mig_stable_perm!` sorts them by counting: the same
    # stable order, nothing allocated.
    beam_bucket::Vector{Int}
    sort_counts::Vector{Int}
end

"""
    _pic_mig_stable_perm!(perm, key, n, kmax, counts) -> perm

The stable permutation of `1:n` that orders `key[1:n]` ascending, for integer
keys in `0:kmax` -- exactly the permutation `sortperm!(perm, key; alg=MergeSort)`
returns (a stable sort's order is unique), by counting into the pooled
`counts` instead of allocating a merge scratch. `counts` is resized to
`kmax + 1`.
"""
function _pic_mig_stable_perm!(perm::Vector{Int}, key::AbstractVector{Int}, n::Int,
                               kmax::Int, counts::Vector{Int})
    length(perm) >= n || throw(ArgumentError("perm holds $(length(perm)) slots for $(n) keys"))
    length(key) >= n || throw(ArgumentError("key holds $(length(key)) entries for $(n) keys"))
    resize!(counts, kmax + 1)
    fill!(counts, 0)
    @inbounds for i in 1:n
        k = key[i]
        0 <= k <= kmax || throw(ArgumentError("migration sort key $(k) outside 0:$(kmax)"))
        counts[k + 1] += 1
    end
    # Exclusive prefix sums: counts[k + 1] becomes the number of keys below k,
    # the slot before the first of key k.
    running = 0
    @inbounds for k in 1:(kmax + 1)
        c = counts[k]
        counts[k] = running
        running += c
    end
    @inbounds for i in 1:n
        slot = counts[key[i] + 1] += 1
        perm[slot] = i
    end
    return perm
end
_PICMigrationScratch{T}() where {T} =
    _PICMigrationScratch{T}(T[], T[], Int[], Int[], Int[], Int[], Int[], Int[], Int[],
                            Int[], Int[],
                            zeros(Float64, 0, 0),
                            Dict{Int,NamedTuple{(:x, :px, :y, :py, :z, :pz),NTuple{6,Vector{T}}}}(),
                            Int[], Int[])

"""The two beams' migration scratch for this collide label."""
function _pic_migration_scratch(::Type{T}, holder::Base.RefValue{Any}) where {T}
    held = holder[]
    held isa Tuple{_PICMigrationScratch{T},_PICMigrationScratch{T}} && return held
    fresh = (_PICMigrationScratch{T}(), _PICMigrationScratch{T}())
    holder[] = fresh
    return fresh
end

"""`buf` as a `k` x `n` matrix, grown if it must be."""
function _pic_mig_matrix!(buf::Vector{T}, k::Int, n::Int) where {T}
    length(buf) < k * n && resize!(buf, k * n)
    return reshape(view(buf, 1:(k * n)), k, n)
end
_pic_mig_ints!(v::Vector{Int}, n::Int) = (resize!(v, n); v)

"""This slice's six coordinate vectors, resized in place."""
function _pic_mig_state!(sc::_PICMigrationScratch{T}, s::Int, n::Int) where {T}
    st = get(sc.states, s, nothing)
    if st === nothing
        st = (x=Vector{T}(undef, n), px=Vector{T}(undef, n), y=Vector{T}(undef, n),
              py=Vector{T}(undef, n), z=Vector{T}(undef, n), pz=Vector{T}(undef, n))
        sc.states[s] = st
        return st
    end
    for v in st
        length(v) == n || resize!(v, n)
    end
    return st
end

"""
Migrate BOTH beams in with ONE exchange.

The migration is the collide's largest MPI term at high rank counts and it is
LATENCY-bound, not bandwidth-bound: at sixty-four ranks a rank holds ~1,400
particles here and sends ~1.2 KB to each of sixty-four peers, so one exchange
is 4,096 tiny messages and four of them ran per collide. Merging the two beams
halves that (2026-09-06 attribution: 8.6 ms of a 39.5 ms collide at sixty-four
ranks, and flat from thirty-two).

Bit-identical, and the seam's ordering contract is what makes it so. Beam 1's
columns are packed first, then beam 2's, each slice-major exactly as before,
and the destination sort is stable; the seam then delivers columns in SENDER
order and, within a sender, in the sender's column order. Bucketing the
arrivals by `(beam, slice)` -- beam the major key, stable -- therefore leaves
each beam's members of each slice in the order two separate exchanges produced:
sender by sender, and within a sender the packing order. Nothing downstream
sees a different sequence, so no fold changes.

The per-rank slice counts ride the same merge: one all-sum over both beams'
slices rather than one each.
"""
function _pic_sliced_migrate_pair_in(rep1::Phase6DRep, slices1, layout1::_PICSlicedLayout,
                                     rep2::Phase6DRep, slices2, layout2::_PICSlicedLayout,
                                     sc::_PICMigrationScratch{T},
                                     sc2::_PICMigrationScratch{T}, ::Type{T}) where {T}
    P = _mp_nranks()
    rank = _mp_rank()
    ns1 = length(layout1.counts); ns2 = length(layout2.counts)
    size(sc.counts) == (ns1 + ns2, P) || (sc.counts = zeros(Float64, ns1 + ns2, P))
    local_counts = sc.counts
    fill!(local_counts, 0.0)
    for s in 1:ns1
        local_counts[s, rank + 1] = length(slices1.indices[s])
    end
    for s in 1:ns2
        local_counts[ns1 + s, rank + 1] = length(slices2.indices[s])
    end
    _mp_allsum!(local_counts)
    prefix1 = zeros(Int, ns1); prefix2 = zeros(Int, ns2)
    for s in 1:ns1, q in 1:rank
        prefix1[s] += Int(local_counts[s, q])
    end
    for s in 1:ns2, q in 1:rank
        prefix2[s] += Int(local_counts[ns1 + s, q])
    end
    ncols1 = sum(length, slices1.indices; init=0)
    ncols2 = sum(length, slices2.indices; init=0)
    ncols = ncols1 + ncols2
    # Row 7 is the slice, row 8 the beam: both travel with the particle so the
    # receiver can bucket without a second message.
    cols = _pic_mig_matrix!(sc.cols, 8, ncols)
    dest = _pic_mig_ints!(sc.dest, ncols)
    home = _pic_mig_ints!(sc.home, ncols)
    beam_home = _pic_mig_ints!(sc.beam_home, ncols)
    c = 0
    for (b, slices, layout, rep, prefix) in ((1, slices1, layout1, rep1, prefix1),
                                             (2, slices2, layout2, rep2, prefix2))
        for s in eachindex(slices.indices)
            for (o, i) in enumerate(slices.indices[s])
                c += 1
                @inbounds begin
                    cols[1, c] = rep.x[i]; cols[2, c] = rep.px[i]
                    cols[3, c] = rep.y[i]; cols[4, c] = rep.py[i]
                    cols[5, c] = rep.z[i]; cols[6, c] = rep.pz[i]
                    cols[7, c] = T(s);     cols[8, c] = T(b)
                end
                dest[c] = _pic_sliced_rank(layout, s, prefix[s] + o)
                home[c] = i
                beam_home[c] = b
            end
        end
    end
    order = _pic_mig_ints!(sc.order, ncols)     # the stable order the exchange applies
    _pic_mig_stable_perm!(order, dest, ncols, P - 1, sc.sort_counts)
    received, from_counts = _mp_exchange_columns(cols, dest)
    m = size(received, 2)
    slice_of = _pic_mig_ints!(sc.slice_of, m)
    beam_of = _pic_mig_ints!(sc.beam_of, m)
    key = _pic_mig_ints!(sc.key, m)
    maxns = max(ns1, ns2)
    for j in 1:m
        @inbounds begin
            slice_of[j] = Int(received[7, j])
            beam_of[j] = Int(received[8, j])
            # Beam is the MAJOR key, so each beam's arrivals stay contiguous and
            # a stable sort keeps sender order inside a slice.
            key[j] = (beam_of[j] - 1) * (maxns + 1) + slice_of[j]
        end
    end
    allbucket = _pic_mig_ints!(sc.bucket, m)
    # Keys run 1:(2 * (maxns + 1)); beam 1's slices sit below beam 2's.
    _pic_mig_stable_perm!(allbucket, key, m, 2 * (maxns + 1), sc.sort_counts)
    senders = _pic_mig_ints!(sc.senders, m)
    j = 0
    for (q, n) in enumerate(from_counts), _ in 1:n
        j += 1
        senders[j] = q - 1
    end
    beams = Vector{_PICSlicedBeam{T}}(undef, 2)
    b0 = 1
    for (b, layout, states_sc, ncols_b) in ((1, layout1, sc, ncols1),
                                            (2, layout2, sc2, ncols2))
        states = Dict{Int,NamedTuple{(:x, :px, :y, :py, :z, :pz),NTuple{6,Vector{T}}}}()
        starts = Dict{Int,Int}()
        mine = _pic_sliced_mine(layout, rank)
        # Beam is the major key of `allbucket`, so this beam's columns are one
        # contiguous run of it starting at `b0`, slice by slice in `mine`'s
        # order: the per-beam bucket is a COPY of that run into this beam's
        # pooled vector, not a `push!`-grown fresh one (F-32). Same values in
        # the same order, so nothing downstream sees a different sequence.
        bstart = b0
        for (s, _) in mine
            n = 0
            while b0 + n <= m && beam_of[allbucket[b0 + n]] == b &&
                  slice_of[allbucket[b0 + n]] == s
                n += 1
            end
            st = _pic_mig_state!(states_sc, s, n)
            for o in 1:n
                col = allbucket[b0 + o - 1]
                @inbounds begin
                    st.x[o] = received[1, col]; st.px[o] = received[2, col]
                    st.y[o] = received[3, col]; st.py[o] = received[4, col]
                    st.z[o] = received[5, col]; st.pz[o] = received[6, col]
                end
            end
            states[s] = st
            starts[s] = b0 - bstart + 1
            b0 += n
        end
        nb = b0 - bstart
        bucket = _pic_mig_ints!(states_sc.beam_bucket, nb)
        copyto!(bucket, 1, allbucket, bstart, nb)
        beams[b] = _PICSlicedBeam{T}(layout, mine, states, bucket, starts, senders,
                                     home, order, ncols_b, nb)
    end
    b0 - 1 == m || error(
        "received $(m) columns but bucketed $(b0 - 1): a column of a slice or beam this rank does not hold")
    return beams[1], beams[2]
end

"""
Migrate BOTH beams back with ONE exchange, the twin of the pair migration in.

Each beam writes its slices into the columns it received -- `bucket` holds
indices into the MERGED arrival -- and the single exchange returns every column
to its sender in the order it was sent, so `beam_home` says which
representation each landing belongs to and `home` says which slot.
"""
function _pic_sliced_migrate_pair_out!(rep1::Phase6DRep, sb1::_PICSlicedBeam{T},
                                       rep2::Phase6DRep, sb2::_PICSlicedBeam{T},
                                       sc::_PICMigrationScratch{T}) where {T}
    m = length(sc.senders)
    cols = _pic_mig_matrix!(sc.out, 6, m)
    for sb in (sb1, sb2)
        for (s, _) in sb.slices
            st = sb.states[s]
            b0 = sb.starts[s]
            for o in eachindex(st.x)
                col = sb.bucket[b0 + o - 1]
                @inbounds begin
                    cols[1, col] = st.x[o]; cols[2, col] = st.px[o]
                    cols[3, col] = st.y[o]; cols[4, col] = st.py[o]
                    cols[5, col] = st.z[o]; cols[6, col] = st.pz[o]
                end
            end
        end
    end
    back, _ = _mp_exchange_columns(cols, sc.senders)
    ncols = length(sc.home)
    size(back, 2) == ncols || error(
        "$(size(back, 2)) columns came home, $(ncols) were sent")
    for k in 1:ncols
        idx = sc.order[k]
        i = sc.home[idx]
        rep = sc.beam_home[idx] == 1 ? rep1 : rep2
        @inbounds begin
            rep.x[i] = back[1, k]; rep.px[i] = back[2, k]
            rep.y[i] = back[3, k]; rep.py[i] = back[4, k]
            rep.z[i] = back[5, k]; rep.pz[i] = back[6, k]
        end
    end
    return nothing
end

# --- scratch ------------------------------------------------------------------

"""Buffers the sliced collide reuses across batches: pools of planes,
potentials, luminosity deposits and records, each taken in order and reset
per batch (every message of a batch is waited before the next)."""
mutable struct _PICSlicedScratch{T}
    planes::Vector{Matrix{T}}
    plane_cursor::Int
    lum::Vector{Matrix{T}}
    lum_cursor::Int
    records::Vector{Vector{T}}
    record_cursor::Int
    fields::Vector{_PICFieldWorkspace{T}}   # Ex, Ey per plane on the field side
    field_cursor::Int
    virts::Vector{Vector{T}}                # the virtual positions, per direction
    virt_cursor::Int
end
_PICSlicedScratch{T}() where {T} =
    _PICSlicedScratch{T}(Matrix{T}[], 0, Matrix{T}[], 0, Vector{T}[], 0, _PICFieldWorkspace{T}[], 0,
                         Vector{T}[], 0)

"""A virtual-position buffer. Kept across collides like the planes: fresh
ones cost a slice of coordinates per pair per direction -- 94 MiB of a 560
MiB collide, measured."""
function _pic_sliced_virt!(sc::_PICSlicedScratch{T}) where {T}
    sc.virt_cursor += 1
    sc.virt_cursor > length(sc.virts) && push!(sc.virts, T[])
    return sc.virts[sc.virt_cursor]
end

function _pic_sliced_plane!(sc::_PICSlicedScratch{T}, nx::Int, ny::Int) where {T}
    sc.plane_cursor += 1
    if sc.plane_cursor > length(sc.planes)
        push!(sc.planes, zeros(T, nx, ny))
    end
    A = sc.planes[sc.plane_cursor]
    size(A) == (nx, ny) || (A = zeros(T, nx, ny); sc.planes[sc.plane_cursor] = A)
    return A
end
function _pic_sliced_lum!(sc::_PICSlicedScratch{T}, nx::Int, ny::Int) where {T}
    sc.lum_cursor += 1
    if sc.lum_cursor > length(sc.lum)
        push!(sc.lum, zeros(T, nx, ny))
    end
    A = sc.lum[sc.lum_cursor]
    size(A) == (nx, ny) || (A = zeros(T, nx, ny); sc.lum[sc.lum_cursor] = A)
    return A
end
function _pic_sliced_record!(sc::_PICSlicedScratch{T}, n::Int) where {T}
    sc.record_cursor += 1
    if sc.record_cursor > length(sc.records)
        push!(sc.records, zeros(T, n))
    end
    v = sc.records[sc.record_cursor]
    length(v) == n || (v = zeros(T, n); sc.records[sc.record_cursor] = v)
    fill!(v, zero(T))
    return v
end
function _pic_sliced_field!(sc::_PICSlicedScratch{T}, nx::Int, ny::Int) where {T}
    sc.field_cursor += 1
    if sc.field_cursor > length(sc.fields)
        push!(sc.fields, _PICFieldWorkspace(zeros(T, 0, 0), zeros(T, nx, ny), zeros(T, nx, ny)))
    end
    f = sc.fields[sc.field_cursor]
    size(f.Ex) == (nx, ny) || (f = _PICFieldWorkspace(zeros(T, 0, 0), zeros(T, nx, ny), zeros(T, nx, ny));
                               sc.fields[sc.field_cursor] = f)
    return f
end
function _pic_sliced_reset!(sc::_PICSlicedScratch)
    sc.plane_cursor = 0; sc.lum_cursor = 0; sc.record_cursor = 0; sc.field_cursor = 0
    sc.virt_cursor = 0
    return nothing
end

# --- the records ---------------------------------------------------------------
#
# A member's record for a pair, 32 numbers: as SOURCE of its direction
# (bounds negated-min/max x 4, sums x 4, count, flag) and as FIELD of the
# other (the same ten), then its slice's first member (x, px, y, py, z),
# which the coordinator takes from the group's first rank; the last slot is
# unused. The coordinator's reduced record, 64 numbers: for each direction
# the source's ten, the field's ten, the source's first member (five), the
# field's first member (five), and a verdict slot.
const _PIC_SLICED_RECORD = 32
const _PIC_SLICED_REDUCED = 64

@inline _pic_sliced_role_offset(as_source::Bool) = as_source ? 0 : 10

# The reduced record's layout, read through names rather than slot literals.
# `_pic_sliced_reduce` below is the one writer; these are what its readers --
# `_pic_sliced_extents`, `_pic_sliced_pair_bad` and the Gaussian-PIC owner in
# gaussian_pic.jl -- consult, so a slot that moves moves once. The gpic copy
# used to repeat `red[61]`, `red[o + 9]` and `red[o + 21..24]` by hand with
# nothing tying it to this file: a moved verdict slot would have read zero and
# let a non-finite pair proceed, a moved origin block would have anchored the
# moments on the wrong point inside the residual grid (2026-10-18 audit, F-43;
# fix batch 4b). Direction `d` (1 or 2) selects the thirty-slot block.
const _PIC_SLICED_VERDICT_SLOT = 61
@inline _pic_sliced_direction_offset(d::Int) = d == 1 ? 0 : 30
"""The source's record count of direction `d`: `2 * nsource` (both drifted planes)."""
@inline _pic_sliced_reduced_source_count(red, d::Int) =
    Int(red[_pic_sliced_direction_offset(d) + 9])
"""The source's first member of direction `d`: `(x, px, y, py)`, the moments' shift origin."""
@inline function _pic_sliced_reduced_source_origin(red, d::Int)
    o = _pic_sliced_direction_offset(d)
    @inbounds return (red[o + 21], red[o + 22], red[o + 23], red[o + 24])
end
"""The coordinator's non-finite verdict on the record bounds."""
@inline _pic_sliced_reduced_bad(red) = red[_PIC_SLICED_VERDICT_SLOT] > 0

"""
This rank's record for pair `(i, j)` from its part of one slice: the extents
and sums of the part as the source of one direction (drifted to the field
slice's edges) and as the field of the other (drifted to the source's
centre), the `_pic_batch_local_extents!` loops on one part.
"""
function _pic_sliced_record(rec::Vector{T}, solver::PICPoissonSolver, part,
                            param_own, param_other, origin) where {T}
    fill!(rec, zero(T))
    ge = Symbol(solver.grid_extent)
    n = length(part.x)
    # as source: drifts to the other slice's edges
    sL = T(0.5) * (T(param_own.center) - T(param_other.lb))
    sR = T(0.5) * (T(param_own.center) - T(param_other.rb))
    if origin !== nothing
        x0 = T(origin[1]) + T(origin[2]) * sL
        y0 = T(origin[3]) + T(origin[4]) * sL
    elseif n > 0
        x0 = part.x[1] + part.px[1] * sL
        y0 = part.y[1] + part.py[1] * sL
    else
        x0 = zero(T); y0 = zero(T)
    end
    xmin = T(Inf); xmax = T(-Inf); ymin = T(Inf); ymax = T(-Inf)
    sxs = zero(T); sxs2 = zero(T); sys = zero(T); sys2 = zero(T)
    for k in 1:n
        @inbounds begin
            xl = part.x[k] + part.px[k] * sL
            yl = part.y[k] + part.py[k] * sL
            xr = part.x[k] + part.px[k] * sR
            yr = part.y[k] + part.py[k] * sR
            xmin = min(xmin, xl, xr); xmax = max(xmax, xl, xr)
            ymin = min(ymin, yl, yr); ymax = max(ymax, yl, yr)
            if ge !== :extrema
                dxl = xl - x0; dxr = xr - x0
                dyl = yl - y0; dyr = yr - y0
                sxs += dxl + dxr; sxs2 += dxl * dxl + dxr * dxr
                sys += dyl + dyr; sys2 += dyl * dyl + dyr * dyr
            end
        end
    end
    bad = n > 0 && !all(isfinite, (xmin, xmax, ymin, ymax))
    @inbounds begin
        rec[1] = -xmin; rec[2] = xmax; rec[3] = -ymin; rec[4] = ymax
        rec[5] = sxs; rec[6] = sxs2; rec[7] = sys; rec[8] = sys2
        rec[9] = T(2 * n); rec[10] = bad ? one(T) : zero(T)
    end
    # as field: drifted to the other slice's centre, without writing the drift
    center = T(param_other.center)
    if origin !== nothing
        s0 = T(0.5) * (T(origin[5]) - center)
        fx0 = T(origin[1]) + s0 * T(origin[2])
        fy0 = T(origin[3]) + s0 * T(origin[4])
    elseif n > 0
        fx0 = part.x[1] + T(0.5) * (part.z[1] - center) * part.px[1]
        fy0 = part.y[1] + T(0.5) * (part.z[1] - center) * part.py[1]
    else
        fx0 = zero(T); fy0 = zero(T)
    end
    fxmin = T(Inf); fxmax = T(-Inf); fymin = T(Inf); fymax = T(-Inf)
    fxs = zero(T); fxs2 = zero(T); fys = zero(T); fys2 = zero(T)
    for k in 1:n
        @inbounds begin
            s = T(0.5) * (part.z[k] - center)
            xd = part.x[k] + s * part.px[k]
            yd = part.y[k] + s * part.py[k]
            fxmin = min(fxmin, xd); fxmax = max(fxmax, xd)
            fymin = min(fymin, yd); fymax = max(fymax, yd)
            if ge !== :extrema
                dx = xd - fx0; dy = yd - fy0
                fxs += dx; fxs2 += dx * dx
                fys += dy; fys2 += dy * dy
            end
        end
    end
    fbad = n > 0 && !all(isfinite, (fxmin, fxmax, fymin, fymax))
    @inbounds begin
        rec[11] = -fxmin; rec[12] = fxmax; rec[13] = -fymin; rec[14] = fymax
        rec[15] = fxs; rec[16] = fxs2; rec[17] = fys; rec[18] = fys2
        rec[19] = T(n); rec[20] = fbad ? one(T) : zero(T)
        if n > 0
            rec[21] = part.x[1]; rec[22] = part.px[1]; rec[23] = part.y[1]
            rec[24] = part.py[1]; rec[25] = part.z[1]
        end
    end
    return rec
end

"""
The coordinator's fold of the members' records into the reduced record:
extents by max (negated minima), sums, counts and flags in group rank order
-- the same additions the all-summed 4c stacks made -- the first member from
each group's first rank. `recs1` are `G1_i`'s records in rank order (source
of direction 1, field of direction 2), `recs2` are `G2_j`'s.
"""
function _pic_sliced_reduce(red::Vector{T}, solver::PICPoissonSolver, recs1, recs2) where {T}
    fill!(red, zero(T))
    fill!(view(red, 1:4), T(-Inf)); fill!(view(red, 11:14), T(-Inf))
    fill!(view(red, 31:34), T(-Inf)); fill!(view(red, 41:44), T(-Inf))
    # direction 1: source = group 1 (its role-0 block), field = group 2 (its role-10 block)
    # direction 2: source = group 2 (role 0), field = group 1 (role 10)
    fold!(dst, off_dst, recs, off_src) = begin
        for r in recs
            @inbounds for k in 1:4
                dst[off_dst + k] = max(dst[off_dst + k], r[off_src + k])
            end
            @inbounds for k in 5:10
                dst[off_dst + k] += r[off_src + k]
            end
        end
        nothing
    end
    fold!(red, 0, recs1, 0)        # d1 source bounds/sums (from G1 as source)
    fold!(red, 10, recs2, 10)      # d1 field (from G2 as field)
    fold!(red, 30, recs2, 0)       # d2 source (from G2 as source)
    fold!(red, 40, recs1, 10)      # d2 field (from G1 as field)
    isempty(recs1) || copyto!(red, 21, recs1[1], 21, 5)   # d1 source origin: G1's first rank
    isempty(recs2) || copyto!(red, 26, recs2[1], 21, 5)   # d1 field origin: G2's first rank
    isempty(recs2) || copyto!(red, 51, recs2[1], 21, 5)   # d2 source origin
    isempty(recs1) || copyto!(red, 56, recs1[1], 21, 5)   # d2 field origin
    bad = red[10] > 0 || red[20] > 0 || red[40] > 0 || red[50] > 0
    red[_PIC_SLICED_VERDICT_SLOT] = bad ? one(T) : zero(T)
    return red
end

"""
The grids of one direction from the reduced record (`d = 1`: offsets 0 and
10; `d = 2`: 30 and 40), the `_pic_batch_prepare!` arithmetic. Returns
`(source_grid0, field_grid0, source_bounds, field_bounds)`.
"""
function _pic_sliced_extents(solver::PICPoissonSolver, ::Type{T}, red, d::Int,
                            param_source, param_field) where {T}
    o = _pic_sliced_direction_offset(d)
    ge = Symbol(solver.grid_extent)
    kext = T(solver.grid_extent_sigma)
    sL = T(0.5) * (T(param_source.center) - T(param_field.lb))
    ns = _pic_sliced_reduced_source_count(red, d)
    ox, opx, oy, opy = _pic_sliced_reduced_source_origin(red, d)
    @inbounds begin
        sxmin = -red[o + 1]; sxmax = red[o + 2]; symin = -red[o + 3]; symax = red[o + 4]
        sxs = red[o + 5]; sxs2 = red[o + 6]; sys = red[o + 7]; sys2 = red[o + 8]
        fxmin = -red[o + 11]; fxmax = red[o + 12]; fymin = -red[o + 13]; fymax = red[o + 14]
        fxs = red[o + 15]; fxs2 = red[o + 16]; fys = red[o + 17]; fys2 = red[o + 18]
        nf = Int(red[o + 19])
        sx0 = T(ox) + T(opx) * sL
        sy0 = T(oy) + T(opy) * sL
        s0 = T(0.5) * (T(red[o + 30]) - T(param_source.center))
        fx0 = T(red[o + 26]) + s0 * T(red[o + 27])
        fy0 = T(red[o + 28]) + s0 * T(red[o + 29])
    end
    sxmin, sxmax = _pic_axis_extent(ge, sxmin, sxmax, sx0, sxs, sxs2, ns, kext)
    symin, symax = _pic_axis_extent(ge, symin, symax, sy0, sys, sys2, ns, kext)
    fxmin, fxmax = _pic_axis_extent(ge, fxmin, fxmax, fx0, fxs, fxs2, nf, kext)
    fymin, fymax = _pic_axis_extent(ge, fymin, fymax, fy0, fys, fys2, nf, kext)
    all(isfinite, (sxmin, sxmax, symin, symax, fxmin, fxmax, fymin, fymax)) ||
        return nothing
    return (sxmin, sxmax, symin, symax, fxmin, fxmax, fymin, fymax)
end

"""
The grids of one direction from the folded record. `extend` widens the
SOURCE extents before the mesh is sized -- Gaussian-PIC's margin, which must
cover the reference Gaussian as well as the particles. `check = false` sizes
the mesh without its refusals (`_pic_interaction_grids_unchecked`, a degenerate
extent giving `nothing`), for a verdict that must reach every rank before any
throw (Gaussian-PIC's margined owner, `_sliced_owner_grids!`).
"""
function _pic_sliced_grids(solver::PICPoissonSolver, ::Type{T}, red, d::Int,
                           param_source, param_field, extend=nothing; check::Bool=true) where {T}
    ext = _pic_sliced_extents(solver, T, red, d, param_source, param_field)
    ext === nothing && return nothing
    sxmin, sxmax, symin, symax, fxmin, fxmax, fymin, fymax = ext
    if extend !== nothing
        sxmin = min(sxmin, extend[1]); sxmax = max(sxmax, extend[2])
        symin = min(symin, extend[3]); symax = max(symax, extend[4])
    end
    grids = check ? _pic_interaction_grids(solver, sxmin, sxmax, symin, symax, fxmin, fxmax, fymin, fymax) :
                    _pic_interaction_grids_unchecked(solver, sxmin, sxmax, symin, symax, fxmin, fxmax, fymin, fymax;
                                                     degenerate=:nothing)
    grids === nothing && return nothing
    source_grid0, field_grid0 = grids
    return (source_grid0, field_grid0,
            (xmin=sxmin, xmax=sxmax, ymin=symin, ymax=symax),
            (xmin=fxmin, xmax=fxmax, ymin=fymin, ymax=fymax))
end

# The final grids of a direction, nine numbers: bad flag, source x0 y0 width
# height, field x0 y0 width height.
const _PIC_SLICED_GRIDS = 9
_pic_sliced_grid_from(v, o) = (x0=v[o + 1], y0=v[o + 2], width=v[o + 3], height=v[o + 4])

# --- tags ------------------------------------------------------------------------
@inline _pic_sliced_tag(pair::Int, code::Int) = (pair - 1) * 32 + code
const _PIC_TAG_RECORD1 = 1      # G1 member's record to the coordinator
const _PIC_TAG_RECORD2 = 2      # G2 member's record
const _PIC_TAG_REDUCED = 3      # coordinator to owner(d): 3 + d - 1
const _PIC_TAG_GRIDS = 5        # owner(d) to members: 5 + d - 1
const _PIC_TAG_PARTIAL = 7      # member to owner(d), plane m: 7 + 3(d-1) + (m-1)
const _PIC_TAG_POTENTIAL = 13   # owner(d) to field members: 13 + 3(d-1) + (m-1)
const _PIC_TAG_LUMEXT1 = 19     # G1 member's luminosity extrema
const _PIC_TAG_LUMEXT2 = 20
const _PIC_TAG_LUMMESH = 21
const _PIC_TAG_LUMDEP1 = 22
const _PIC_TAG_LUMDEP2 = 23
# The :sigma origin messages take two codes INSIDE the pair's tag space
# (`_PIC_TAG_ORIGIN1`/`2`, below). A band of their own above the pairs'
# collided with the pair band from a few hundred pairs on, and a slice-keyed
# tag also leaned on MPI's non-overtaking rule to keep consecutive origins of
# one slice in order; per-pair codes need neither argument (the 4e review).
# A batch holds at most one pair per slice, so the batched loop's per-slice
# exchange is per-pair too and takes the same tags.

# --- one pair's bookkeeping on this rank -----------------------------------------------

"""
What this rank is to pair `(i, j)` of the batch: member of the source group
of direction 1 (`in1`), of direction 2 (`in2`), the coordinator, the owner
of either direction; and the buffers its roles fill.
"""
mutable struct _PICSlicedPair{T}
    p::Int                       # position in the collision order
    i::Int
    j::Int
    pair::Int                    # tag base
    in1::Bool
    in2::Bool
    coord::Int
    owner::NTuple{2,Int}
    param1::NamedTuple{(:weight, :lb, :center, :rb),NTuple{4,T}}
    param2::NamedTuple{(:weight, :lb, :center, :rb),NTuple{4,T}}
    rec1::Union{Nothing,Vector{T}}
    rec2::Union{Nothing,Vector{T}}
    recs_in::Vector{Vector{T}}   # coordinator: G1's then G2's records
    reduced::Union{Nothing,Vector{T}}
    grids_out::NTuple{2,Union{Nothing,Vector{T}}}   # owner(d)'s grids message
    grids_in::NTuple{2,Union{Nothing,Vector{T}}}    # a member's received grids per direction
    owned::NTuple{2,Any}         # owner(d): (source_grid, field_grid, green_fft) or nothing
    partials_in::NTuple{2,Vector{Vector{Matrix{T}}}}  # owner(d): per plane, the group's partials
    potentials_in::NTuple{2,Vector{Matrix{T}}}        # field member: per plane
    potentials_out::NTuple{2,Vector{Matrix{T}}}       # owner(d): per plane
    vx1::Vector{T}; vy1::Vector{T}                    # virtual positions of my part of slice i
    vx2::Vector{T}; vy2::Vector{T}                    # of my part of slice j
    lumext::Union{Nothing,Vector{T}}
    lumexts_in::Vector{Vector{T}}
    lummesh::Union{Nothing,Vector{T}}
    lumdep1::Union{Nothing,Matrix{T}}
    lumdep2::Union{Nothing,Matrix{T}}
    lumdeps_in::NTuple{2,Vector{Matrix{T}}}
    bad::Bool
end

function _pic_sliced_pair(::Type{T}, p, i, j, ns2, in1, in2, coord, owner, param1, param2) where {T}
    none = Union{Nothing,Vector{T}}
    return _PICSlicedPair{T}(p, i, j, (i - 1) * ns2 + j, in1, in2, coord, owner,
        param1, param2, nothing, nothing, Vector{T}[], nothing,
        (nothing, nothing), (nothing, nothing), (nothing, nothing),
        (Vector{Matrix{T}}[], Vector{Matrix{T}}[]), (Matrix{T}[], Matrix{T}[]),
        (Matrix{T}[], Matrix{T}[]), T[], T[], T[], T[], nothing, Vector{T}[], nothing,
        nothing, nothing, (Matrix{T}[], Matrix{T}[]), false)
end

# --- what a solver contributes to the sliced protocol --------------------------
#
# The transport below -- the layout, the migration, the pools, the tags, the
# two loops -- is the same for every solver that collides slice against
# slice. What differs is the RECORD each member sends (what its part
# contributes to the pair's shared quantities), what the owner makes of the
# folded record, and the three leaves that touch particles. Those are
# dispatched on the solver; everything else is shared, which is what keeps
# the PIC path's bits where they were when Gaussian-PIC joined it.

"""How many numbers a member's record, the coordinator's folded record and
the owner's grids message hold for this solver."""
_sliced_record_len(::PICPoissonSolver) = _PIC_SLICED_RECORD
_sliced_reduced_len(::PICPoissonSolver) = _PIC_SLICED_REDUCED
_sliced_grids_len(::PICPoissonSolver) = _PIC_SLICED_GRIDS

"""Whether the slice's globally-first member must reach every member of its
group before the records are built. PIC needs it only for the `:sigma`
extent estimator, whose shift origin it is; Gaussian-PIC needs it always,
because its moments are shifted sums and only a shared origin makes the
group's fold the serial sum."""
_sliced_needs_origin(solver::PICPoissonSolver) = Symbol(solver.grid_extent) === :sigma

"""The PIC solver whose grid, deposit and Green table a solver uses."""
_sliced_pic(solver::PICPoissonSolver) = solver

# --- the leaves: the arithmetic BOTH loops run ---------------------------------
#
# The batched loop (`:sequential`) and the dataflow loop (`:wavefront`) differ
# only in WHEN a pair's stages run, never in what they compute -- so every
# number either produces comes from the functions below, and the launcher's
# `:sequential == :default` arm pins the two loops to the same bits on every
# gate. Nothing here communicates.

"""
One direction's deposits on a source part: the dropped count against the
source mesh, then each plane's interior at the drift its node sits at.
"""
function _pic_sliced_deposit!(planes, solver::PICPoissonSolver, part, param_source,
                              param_field, source_grid, workspace::_PICCPUWorkspace,
                              ::Type{T}) where {T}
    nx, ny = solver.grid
    sL = T(0.5) * (T(param_source.center) - T(param_field.lb))
    sR = T(0.5) * (T(param_source.center) - T(param_field.rb))
    hx = T(source_grid.width) / T(nx - 1)
    hy = T(source_grid.height) / T(ny - 1)
    x0 = T(source_grid.x0); y0 = T(source_grid.y0)
    if Symbol(solver.grid_extent) !== :extrema
        workspace.dropped[] += _pic_count_outside_box_drifted(
            part.x, part.px, part.y, part.py, sL, sR,
            source_grid.x0, source_grid.x0 + source_grid.width,
            source_grid.y0, source_grid.y0 + source_grid.height)
    end
    for m in eachindex(planes)
        s = m == 1 ? sL : m == 2 ? sR : T(0.5) * (sL + sR)
        plane = planes[m]
        fill!(plane, zero(T))
        _pic_deposit_drifted!(plane, solver.deposit_method, part.x, part.px, part.y, part.py,
                              T(s), x0, y0, hx, hy, nx, ny, workspace)
    end
    return planes
end

"""The source part's virtual positions at the luminosity plane, read BEFORE
any kick of that part."""
function _pic_sliced_virtual!(vx, vy, part, param_source, param_field, ::Type{T}) where {T}
    sM = T(0.5) * (T(param_source.center) - T(param_field.center))
    n = length(part.x)
    resize!(vx, n); resize!(vy, n)
    _pic_map_particles(n) do first_i, last_i
        _pic_virtual_positions_range!(vx, vy, part, sM, first_i, last_i)
    end
    return nothing
end

"""
One plane on its owner: the group's partials summed IN GROUP RANK ORDER --
never on arrival, which is what keeps the sum the serial one -- into the
padded plane's interior, the FFT convolution with the pair's Green table,
and the potential's interior out.
"""
function _pic_sliced_solve_plane!(phi, partials, green_fft, workspace::_PICCPUWorkspace,
                                  nx::Int, ny::Int, ::Type{T}) where {T}
    charge = workspace.charge
    fill!(charge, zero(T))
    interior = view(charge, 1:nx, 1:ny)
    for partial in partials
        interior .+= partial
    end
    spectral = workspace.spectral
    spectral .= charge
    workspace.fft_plan * spectral
    spectral .*= green_fft
    workspace.ifft_plan * spectral
    for jj in 1:ny, ii in 1:nx
        @inbounds phi[ii, jj] = real(spectral[ii, jj])
    end
    return phi
end

"""
One direction's field work on a field part: the gradients of the gathered
potentials, the drift, the dropped count against the mesh the kick reads,
and the kick.
"""
function _pic_sliced_kick!(fields, solver::PICPoissonSolver, field, potentials,
                           source_grid, field_grid, param_source, param_field, kbb,
                           workspace::_PICCPUWorkspace, ::Type{T}) where {T}
    nx, ny = solver.grid
    hx = T(source_grid.width) / T(nx - 1)
    hy = T(source_grid.height) / T(ny - 1)
    fourth = _pic_fourth_order(solver)
    for m in eachindex(fields)
        fw = fields[m]
        _pic_field!(fw.Ex, fw.Ey, potentials[m], hx, hy, fourth)
    end
    nfield = length(field.x)
    center = T(param_source.center)
    for k in 1:nfield
        @inbounds begin
            s = T(0.5) * (field.z[k] - center)
            field.x[k] += s * field.px[k]
            field.y[k] += s * field.py[k]
            if solver.longitudinal_kick
                field.pz[k] -= T(0.25) * (field.px[k] * field.px[k] + field.py[k] * field.py[k])
            end
        end
    end
    if Symbol(solver.grid_extent) !== :extrema
        workspace.dropped[] += _pic_count_outside_box(
            field.x, field.y,
            field_grid.x0, field_grid.x0 + field_grid.width,
            field_grid.y0, field_grid.y0 + field_grid.height)
    end
    kick_scale = T(2) * T(kbb)
    hzi, zbias = _slice_interpolation_parameters(T(param_field.lb), T(param_field.rb))
    phiL = potentials[1]; phiR = potentials[2]
    L = fields[1]; R = fields[2]
    if length(potentials) == 3
        phiM = potentials[3]; M = fields[3]
        _pic_map_particles(nfield) do first_i, last_i
            _pic_apply_kick_quadratic_range!(
                solver, field, field_grid, phiL, L.Ex, L.Ey, phiM, M.Ex, M.Ey,
                phiR, R.Ex, R.Ey, kick_scale, hzi, zbias, center, T, first_i, last_i)
        end
    else
        _pic_map_particles(nfield) do first_i, last_i
            _pic_apply_kick_range!(
                solver, field, field_grid, phiL, L.Ex, L.Ey, phiR, R.Ex, R.Ey,
                kick_scale, hzi, zbias, center, T, first_i, last_i)
        end
    end
    return nothing
end

"""
The pair's luminosity on its coordinator: each beam's deposits folded in
group rank order, then the overlap sum over the full deposit extent.
"""
function _pic_sliced_overlap(q1, q2, q1s, q2s, mesh, klum, lnx::Int, lny::Int,
                             ::Type{T}) where {T}
    fill!(q1, zero(T)); fill!(q2, zero(T))
    for q in q1s
        q1 .+= q
    end
    for q in q2s
        q2 .+= q
    end
    lum = zero(T)
    for jj in 1:(lny + 1), ii in 1:(lnx + 1)
        @inbounds lum += q1[ii, jj] * q2[ii, jj]
    end
    return lum * T(klum) * mesh[5] * mesh[6]
end

"""
    _pic_sliced_pair_bad(solver, T, red, param1, param2) -> Bool

The pair's non-finite verdict, the SAME on every rank that evaluates it from
the folded record: the coordinator's flag (`red[61]`, a non-finite record
bound) or a non-finite mesh extent in EITHER direction. Both owners take it
from the same numbers, so they agree with each other and, through the grids
message, with every member. Taken per direction -- each owner judging only
its own extents -- a pair whose `:sigma` estimator overflowed as a source
(nonzero drift) and not as a field (zero drift) was finite in one direction
and not the other: the members skipped it on either flag, the owner of the
finite direction did not, and that owner then waited for partials no member
sent -- a deadlock where the design promises the agreed throw (2026-10-18
audit, F-11; the trigger needs |px| ~ 1e22 in Float32, priced latent).

A FINITE extent whose Green table cannot be represented in `T`
(`_pic_green_representable`) is bad too, in either direction, for the same
reason (plan step 4): the F-11 fixture's Gaussian-PIC arm, whose `:extrema`
extents were finite (+-1.5e20 in Float32), built an all-NaN table silently,
and `_pic_interaction_grids`' named refusal, taken by one owner alone, would
leave its peers in the next receive. The verdict reads the meshes the owners
would build (`_pic_interaction_grids_unchecked`); a degenerate extent is left
to the refusal where the mesh is built, as before. The named refusal goes to
the rank's `_PIC_SLICED_REFUSAL_NOTES` (when the collide set one), which the
agreed throw at the end of `_sliced_collide!` carries.
"""
function _pic_sliced_pair_bad(solver::PICPoissonSolver, ::Type{T}, red, param1, param2) where {T}
    _pic_sliced_reduced_bad(red) && return true
    ext1 = _pic_sliced_extents(solver, T, red, 1, param1, param2)
    ext1 === nothing && return true
    ext2 = _pic_sliced_extents(solver, T, red, 2, param2, param1)
    ext2 === nothing && return true
    for (d, ext) in ((1, ext1), (2, ext2))
        grids = _pic_interaction_grids_unchecked(solver, ext...; degenerate=:nothing)
        grids === nothing && continue
        _pic_green_representable(solver, T, grids...) && continue
        notes = _PIC_SLICED_REFUSAL_NOTES[]
        if notes !== nothing
            sxmin, sxmax, symin, symax, fxmin, fxmax, fymin, fymax = ext
            push!(notes, sprint(showerror, _pic_green_unrepresentable_error(
                solver, T, "PIC slice-aligned collide, direction $(d)",
                max(sxmax - sxmin, fxmax - fxmin), max(symax - symin, fymax - fymin), grids[1])))
        end
        return true
    end
    return false
end

"""Where the slice-aligned verdict leaves the named reason of a pair it found
bad for a cause no flag can carry (a Green table its type cannot represent),
for the agreed throw to state on the rank that saw it; `nothing` outside a
collide (a direct verdict call records nothing)."""
const _PIC_SLICED_REFUSAL_NOTES = Base.ScopedValues.ScopedValue{Union{Nothing,Vector{String}}}(nothing)

"""
    _sliced_owner_grids!(g, solver, T, red, d, param1, param2,
                         workspace, green_cache, cache_key) -> owned or nothing

One direction's mesh on its owner: the pair's verdict (`_pic_sliced_pair_bad`,
joint across both directions), the extents from the coordinator's folded
record, the grids, the pair's Green table, and the message `g` that tells
every member of the pair what the owner decided. `nothing` (with `g[1]` set)
when the pair is bad; `param1`/`param2` are the pair's two slice parameters
(direction `d` reads `param_source = d == 1 ? param1 : param2`), passed whole
so the verdict can see both directions.
"""
function _sliced_owner_grids!(g, solver::PICPoissonSolver, ::Type{T}, red, d::Int,
                              param1, param2, workspace::_PICCPUWorkspace,
                              green_cache, cache_key) where {T}
    if _pic_sliced_pair_bad(solver, T, red, param1, param2)
        g[1] = one(T)
        return nothing
    end
    param_source = d == 1 ? param1 : param2
    param_field = d == 1 ? param2 : param1
    grids = _pic_sliced_grids(solver, T, red, d, param_source, param_field)
    # The verdict above saw this direction's extents finite; the grids are a
    # function of the same numbers, so `nothing` here is an invariant broken.
    grids === nothing && error(
        "PIC sliced collide: direction $(d) of a pair the joint verdict passed has no finite mesh")
    source_grid0, field_grid0, sbnd, fbnd = grids
    source_grid, field_grid, green_fft = _pic_cached_green!(
        workspace, solver, T, green_cache, cache_key, source_grid0, field_grid0, sbnd, fbnd)
    # the no-cache path returns the workspace's own table; keep a copy
    green_fft === workspace.green_fft && (green_fft = copy(green_fft))
    _sliced_write_grids!(g, source_grid, field_grid, T)
    return (source_grid, field_grid, green_fft)
end

"""The nine numbers every solver's grids message starts with."""
function _sliced_write_grids!(g, source_grid, field_grid, ::Type{T}) where {T}
    @inbounds begin
        g[2] = T(source_grid.x0); g[3] = T(source_grid.y0)
        g[4] = T(source_grid.width); g[5] = T(source_grid.height)
        g[6] = T(field_grid.x0); g[7] = T(field_grid.y0)
        g[8] = T(field_grid.width); g[9] = T(field_grid.height)
    end
    return g
end

"""
    _sliced_solve_plane!(phi, solver, partials, green_fft, workspace, nx, ny,
                         m, grids_in, T)

One plane on its owner. PIC folds and solves; a solver with a control
variate subtracts it from the folded charge before the solve, which is why
the plane index and the owner's grids message are passed.
"""
_sliced_solve_plane!(phi, solver::PICPoissonSolver, partials, green_fft,
                     workspace::_PICCPUWorkspace, nx::Int, ny::Int, m::Int, grids_in,
                     ::Type{T}) where {T} =
    _pic_sliced_solve_plane!(phi, partials, green_fft, workspace, nx, ny, T)

"""
    _sliced_kick!(fields, solver, field, potentials, source_grid, field_grid,
                  param_source, param_field, kbb, workspace, grids_in, T)

One direction's field work on a field part.
"""
_sliced_kick!(fields, solver::PICPoissonSolver, field, potentials, source_grid,
              field_grid, param_source, param_field, kbb, workspace::_PICCPUWorkspace,
              grids_in, ::Type{T}) where {T} =
    _pic_sliced_kick!(fields, solver, field, potentials, source_grid, field_grid,
                      param_source, param_field, kbb, workspace, T)

"""The distinct ranks of both groups, ascending."""
function _pic_sliced_members(g1::UnitRange{Int}, g2::UnitRange{Int})
    ranks = Int[]
    for r in g1; push!(ranks, r); end
    for r in g2; r in g1 || push!(ranks, r); end
    return sort!(ranks)
end

# --- the collide ---------------------------------------------------------------------

"""
The slice-aligned collide of one batch list. Fills `ran` and `lum_parts`
(this rank's coordinated pairs; the caller all-sums the vector) and leaves
the kicked coordinates in the sliced beams.
"""
function _pic_collide_sliced!(sb1::_PICSlicedBeam{T}, sb2::_PICSlicedBeam{T}, batches, order,
                              pair_pos, lum_parts, ran, solver,
                              slices1, slices2, workspace::_PICCPUWorkspace, green_cache,
                              sc::_PICSlicedScratch{T}, kbb1, kbb2, klum,
                              compute_luminosity::Bool) where {T}
    pic = _sliced_pic(solver)
    P = _mp_nranks()
    rank = _mp_rank()
    ns1 = length(sb1.layout.counts)
    ns2 = length(sb2.layout.counts)
    nx, ny = pic.grid
    lnx, lny = _pic_luminosity_grid(pic)
    nplanes = _pic_quadratic_slice(pic) ? 3 : 2
    origins = _sliced_needs_origin(solver)
    reqs = _mp_requests()
    nbad = 0
    _mp_check_tag_bound(_pic_sliced_tag(ns1 * ns2, _PIC_TAG_CODES))
    # The :sigma origins: each slice's estimator is shifted about the slice's
    # first member AS IT IS AT THAT PAIR -- kicked by the pairs before it --
    # so each group's first rank tells the other members its current first
    # member before every batch the slice takes part in (stage 0, under
    # :sigma only; one small hop). Held outside the per-batch pool.
    origins1 = Dict{Int,Vector{T}}()
    origins2 = Dict{Int,Vector{T}}()
    if origins
        for (sb, org) in ((sb1, origins1), (sb2, origins2)), (s, _) in sb.slices
            org[s] = zeros(T, 5)
        end
    end
    partials_sent = 0; partials_received = 0; potentials_sent = 0; potentials_received = 0
    lum_sent = 0; lum_received = 0; messages = 0; pairs_coordinated = 0; planes_solved = 0
    for batch in batches
        _pic_sliced_reset!(sc)
        # the pairs of this batch, in (i, j) order, with this rank's roles
        pairs = _PICSlicedPair{T}[]
        canon = sort([(pr.i, pr.j) for pr in batch])
        for (q, (i, j)) in enumerate(canon)
            n1 = sb1.layout.counts[i]
            n2 = sb2.layout.counts[j]
            p = pair_pos[(i, j)]
            if n1 == 0 || n2 == 0
                ran[p] = false
                continue
            end
            ran[p] = true
            g1 = sb1.layout.groups[i]
            g2 = sb2.layout.groups[j]
            in1 = rank in g1
            in2 = rank in g2
            coord = first(g1)
            owner = ((2 * (q - 1)) % P, (2 * (q - 1) + 1) % P)
            involved = in1 || in2 || rank == coord || rank == owner[1] || rank == owner[2]
            involved || continue
            param1 = (weight=T(slices1.weight[i]), lb=T(slices1.boundary[i]),
                      center=T(slices1.center[i]), rb=T(slices1.boundary[i + 1]))
            param2 = (weight=T(slices2.weight[j]), lb=T(slices2.boundary[j]),
                      center=T(slices2.center[j]), rb=T(slices2.boundary[j + 1]))
            push!(pairs, _pic_sliced_pair(T, p, i, j, ns2, in1, in2, coord, owner, param1, param2))
        end
        # --- stage 0: the current first member of each slice in play
        if origins
            for pr in pairs, (sb, org, code, s, in_group) in
                    ((sb1, origins1, _PIC_TAG_ORIGIN1, pr.i, pr.in1),
                     (sb2, origins2, _PIC_TAG_ORIGIN2, pr.j, pr.in2))
                in_group || continue
                group = sb.layout.groups[s]
                v = org[s]
                st = sb.states[s]
                if rank == first(group)
                    fill!(v, zero(T))
                    if !isempty(st.x)
                        v[1] = st.x[1]; v[2] = st.px[1]; v[3] = st.y[1]; v[4] = st.py[1]; v[5] = st.z[1]
                    end
                    for r in group
                        r == rank && continue
                        push!(reqs, _mp_isend(v, r, _pic_sliced_tag(pr.pair, code)))
                        messages += 1
                    end
                else
                    push!(reqs, _mp_irecv!(v, first(group), _pic_sliced_tag(pr.pair, code)))
                end
            end
            _mp_wait_all(reqs, :wait_origins)
        end
        # --- stage 1: records to the coordinator ----------------------------------
        for pr in pairs
            g1 = sb1.layout.groups[pr.i]; g2 = sb2.layout.groups[pr.j]
            if pr.in1
                pr.rec1 = _pic_sliced_record(_pic_sliced_record!(sc, _sliced_record_len(solver)),
                                             solver, sb1.states[pr.i], pr.param1, pr.param2,
                                             origins ? origins1[pr.i] : nothing)
                push!(reqs, _mp_isend(pr.rec1, pr.coord, _pic_sliced_tag(pr.pair, _PIC_TAG_RECORD1)))
                messages += 1
            end
            if pr.in2
                pr.rec2 = _pic_sliced_record(_pic_sliced_record!(sc, _sliced_record_len(solver)),
                                             solver, sb2.states[pr.j], pr.param2, pr.param1,
                                             origins ? origins2[pr.j] : nothing)
                push!(reqs, _mp_isend(pr.rec2, pr.coord, _pic_sliced_tag(pr.pair, _PIC_TAG_RECORD2)))
                messages += 1
            end
            if rank == pr.coord
                pairs_coordinated += 1
                for r in g1
                    v = _pic_sliced_record!(sc, _sliced_record_len(solver))
                    push!(pr.recs_in, v)
                    push!(reqs, _mp_irecv!(v, r, _pic_sliced_tag(pr.pair, _PIC_TAG_RECORD1)))
                end
                for r in g2
                    v = _pic_sliced_record!(sc, _sliced_record_len(solver))
                    push!(pr.recs_in, v)
                    push!(reqs, _mp_irecv!(v, r, _pic_sliced_tag(pr.pair, _PIC_TAG_RECORD2)))
                end
            end
        end
        _mp_wait_all(reqs, :wait_records)
        # --- the coordinator reduces and tells the owners --------------------------
        for pr in pairs
            if rank == pr.coord
                n1 = length(sb1.layout.groups[pr.i])
                pr.reduced = _pic_sliced_reduce(_pic_sliced_record!(sc, _sliced_reduced_len(solver)),
                                                solver, view(pr.recs_in, 1:n1),
                                                view(pr.recs_in, (n1 + 1):length(pr.recs_in)))
                for d in 1:2
                    push!(reqs, _mp_isend(pr.reduced, pr.owner[d], _pic_sliced_tag(pr.pair, _PIC_TAG_REDUCED + d - 1)))
                    messages += 1
                end
            end
            for d in 1:2
                rank == pr.owner[d] || continue
                v = _pic_sliced_record!(sc, _sliced_reduced_len(solver))
                pr.grids_out = Base.setindex(pr.grids_out, v, d)   # reuse the slot to hold the received reduced record for now
                push!(reqs, _mp_irecv!(v, pr.coord, _pic_sliced_tag(pr.pair, _PIC_TAG_REDUCED + d - 1)))
            end
        end
        _mp_wait_all(reqs, :wait_reduced)
        # --- the owners form the grids and tell the members ---------------------------
        for pr in pairs
            members = _pic_sliced_members(sb1.layout.groups[pr.i], sb2.layout.groups[pr.j])
            for d in 1:2
                if rank == pr.owner[d]
                    red = pr.grids_out[d]
                    g = _pic_sliced_record!(sc, _sliced_grids_len(solver))
                    owned = _sliced_owner_grids!(g, solver, T, red, d, pr.param1,
                                                 pr.param2, workspace, green_cache,
                                                 (pr.i, pr.j, d))
                    pr.owned = Base.setindex(pr.owned, owned, d)
                    pr.grids_out = Base.setindex(pr.grids_out, g, d)
                    for r in members
                        push!(reqs, _mp_isend(g, r, _pic_sliced_tag(pr.pair, _PIC_TAG_GRIDS + d - 1)))
                        messages += 1
                    end
                end
                if pr.in1 || pr.in2
                    v = _pic_sliced_record!(sc, _sliced_grids_len(solver))
                    pr.grids_in = Base.setindex(pr.grids_in, v, d)
                    push!(reqs, _mp_irecv!(v, pr.owner[d], _pic_sliced_tag(pr.pair, _PIC_TAG_GRIDS + d - 1)))
                end
            end
        end
        _mp_wait_all(reqs, :wait_grids)
        # --- stage 2: deposits to the owners, virtual positions -------------------------
        for pr in pairs
            if pr.in1 || pr.in2
                pr.bad = pr.grids_in[1][1] > 0 || pr.grids_in[2][1] > 0
            elseif pr.owned[1] === nothing && pr.owned[2] === nothing &&
                   (rank == pr.owner[1] || rank == pr.owner[2])
                pr.bad = true
            end
            pr.bad && (nbad += 1)
            pr.bad && continue
            for d in 1:2
                as_source = d == 1 ? pr.in1 : pr.in2
                as_source || continue
                part = d == 1 ? sb1.states[pr.i] : sb2.states[pr.j]
                param_source = d == 1 ? pr.param1 : pr.param2
                param_field = d == 1 ? pr.param2 : pr.param1
                source_grid = _pic_sliced_grid_from(pr.grids_in[d], 1)
                planes = [_pic_sliced_plane!(sc, nx, ny) for _ in 1:nplanes]
                _pic_sliced_deposit!(planes, pic, part, param_source, param_field,
                                     source_grid, workspace, T)
                for m in 1:nplanes
                    push!(reqs, _mp_isend(planes[m], pr.owner[d],
                                          _pic_sliced_tag(pr.pair, _PIC_TAG_PARTIAL + 3 * (d - 1) + m - 1)))
                    partials_sent += 1
                end
                # the source's virtual positions, before anything kicks this part
                vx = _pic_sliced_virt!(sc); vy = _pic_sliced_virt!(sc)
                d == 1 ? (pr.vx1 = vx; pr.vy1 = vy) : (pr.vx2 = vx; pr.vy2 = vy)
                _pic_sliced_virtual!(vx, vy, part, param_source, param_field, T)
            end
            for d in 1:2
                rank == pr.owner[d] || continue
                pr.owned[d] === nothing && continue
                src_group = d == 1 ? sb1.layout.groups[pr.i] : sb2.layout.groups[pr.j]
                perplane = pr.partials_in[d]
                for m in 1:nplanes
                    got = Matrix{T}[]
                    for r in src_group
                        plane = _pic_sliced_plane!(sc, nx, ny)
                        push!(got, plane)
                        push!(reqs, _mp_irecv!(plane, r, _pic_sliced_tag(pr.pair, _PIC_TAG_PARTIAL + 3 * (d - 1) + m - 1)))
                        partials_received += 1
                    end
                    push!(perplane, got)
                end
            end
        end
        _mp_wait_all(reqs, :wait_deposits)
        # --- the owners fold, solve and send the potentials -------------------------------
        for pr in pairs
            pr.bad && continue
            for d in 1:2
                rank == pr.owner[d] || continue
                owned = pr.owned[d]
                owned === nothing && continue
                _, _, green_fft = owned
                field_group = d == 1 ? sb2.layout.groups[pr.j] : sb1.layout.groups[pr.i]
                for m in 1:nplanes
                    phi = _sliced_solve_plane!(_pic_sliced_plane!(sc, nx, ny), solver,
                                               pr.partials_in[d][m], green_fft,
                                               workspace, nx, ny, m, pr.grids_out[d], T)
                    planes_solved += 1
                    push!(pr.potentials_out[d], phi)
                    for r in field_group
                        push!(reqs, _mp_isend(phi, r, _pic_sliced_tag(pr.pair, _PIC_TAG_POTENTIAL + 3 * (d - 1) + m - 1)))
                        potentials_sent += 1
                    end
                end
            end
            for d in 1:2
                as_field = d == 1 ? pr.in2 : pr.in1
                as_field || continue
                for m in 1:nplanes
                    phi = _pic_sliced_plane!(sc, nx, ny)
                    push!(pr.potentials_in[d], phi)
                    push!(reqs, _mp_irecv!(phi, pr.owner[d], _pic_sliced_tag(pr.pair, _PIC_TAG_POTENTIAL + 3 * (d - 1) + m - 1)))
                    potentials_received += 1
                end
            end
        end
        _mp_wait_all(reqs, :wait_potentials)
        # --- the field members take the gradient and kick ---------------------------------
        for pr in pairs
            pr.bad && continue
            for d in 1:2
                as_field = d == 1 ? pr.in2 : pr.in1
                as_field || continue
                field = d == 1 ? sb2.states[pr.j] : sb1.states[pr.i]
                param_source = d == 1 ? pr.param1 : pr.param2
                param_field = d == 1 ? pr.param2 : pr.param1
                kbb = d == 1 ? kbb2 : kbb1
                source_grid = _pic_sliced_grid_from(pr.grids_in[d], 1)
                field_grid = _pic_sliced_grid_from(pr.grids_in[d], 5)
                fields = [_pic_sliced_field!(sc, nx, ny) for _ in 1:nplanes]
                _sliced_kick!(fields, solver, field, pr.potentials_in[d],
                              source_grid, field_grid, param_source, param_field,
                              kbb, workspace, pr.grids_in[d], T)
            end
        end
        # --- stage 3: the luminosity ------------------------------------------------------
        compute_luminosity || continue
        for pr in pairs
            pr.bad && continue
            g1 = sb1.layout.groups[pr.i]; g2 = sb2.layout.groups[pr.j]
            for (as, vx, vy, code) in ((pr.in1, pr.vx1, pr.vy1, _PIC_TAG_LUMEXT1),
                                       (pr.in2, pr.vx2, pr.vy2, _PIC_TAG_LUMEXT2))
                as || continue
                v = _pic_sliced_record!(sc, 4)
                v[1] = -_pic_extremum(minimum, vx, T(Inf)); v[2] = _pic_extremum(maximum, vx, T(-Inf))
                v[3] = -_pic_extremum(minimum, vy, T(Inf)); v[4] = _pic_extremum(maximum, vy, T(-Inf))
                code == _PIC_TAG_LUMEXT1 ? (pr.lumext = v) : nothing
                push!(reqs, _mp_isend(v, pr.coord, _pic_sliced_tag(pr.pair, code)))
                messages += 1
            end
            if rank == pr.coord
                for (g, code) in ((g1, _PIC_TAG_LUMEXT1), (g2, _PIC_TAG_LUMEXT2)), r in g
                    v = _pic_sliced_record!(sc, 4)
                    push!(pr.lumexts_in, v)
                    push!(reqs, _mp_irecv!(v, r, _pic_sliced_tag(pr.pair, code)))
                end
            end
        end
        _mp_wait_all(reqs, :wait_lum_extents)
        for pr in pairs
            pr.bad && continue
            members = _pic_sliced_members(sb1.layout.groups[pr.i], sb2.layout.groups[pr.j])
            if rank == pr.coord
                xmin = T(Inf); xmax = T(-Inf); ymin = T(Inf); ymax = T(-Inf)
                for v in pr.lumexts_in
                    xmin = min(xmin, -v[1]); xmax = max(xmax, v[2])
                    ymin = min(ymin, -v[3]); ymax = max(ymax, v[4])
                end
                mesh = _pic_luminosity_mesh(pic, T, xmin, xmax, ymin, ymax)
                mv = _pic_sliced_record!(sc, 6)
                mv[1] = mesh.xmin; mv[2] = mesh.ymin; mv[3] = mesh.hx; mv[4] = mesh.hy
                mv[5] = mesh.hxi; mv[6] = mesh.hyi
                pr.lummesh = mv
                for r in members
                    push!(reqs, _mp_isend(mv, r, _pic_sliced_tag(pr.pair, _PIC_TAG_LUMMESH)))
                    messages += 1
                end
            end
            if pr.in1 || pr.in2
                mv = _pic_sliced_record!(sc, 6)
                pr.lummesh = mv
                push!(reqs, _mp_irecv!(mv, pr.coord, _pic_sliced_tag(pr.pair, _PIC_TAG_LUMMESH)))
            end
        end
        _mp_wait_all(reqs, :wait_lum_mesh)
        method = _pic_luminosity_deposit_method(pic)
        for pr in pairs
            pr.bad && continue
            g1 = sb1.layout.groups[pr.i]; g2 = sb2.layout.groups[pr.j]
            mv = pr.lummesh
            for (as, vx, vy, code) in ((pr.in1, pr.vx1, pr.vy1, _PIC_TAG_LUMDEP1),
                                       (pr.in2, pr.vx2, pr.vy2, _PIC_TAG_LUMDEP2))
                as || continue
                q = _pic_sliced_lum!(sc, lnx + 1, lny + 1)
                fill!(q, zero(T))
                _pic_deposit!(q, method, vx, vy, mv[1], mv[2], mv[3], mv[4], lnx + 1, lny + 1)
                push!(reqs, _mp_isend(q, pr.coord, _pic_sliced_tag(pr.pair, code)))
                lum_sent += 1
            end
            if rank == pr.coord
                for (g, code, slot) in ((g1, _PIC_TAG_LUMDEP1, 1), (g2, _PIC_TAG_LUMDEP2, 2)), r in g
                    q = _pic_sliced_lum!(sc, lnx + 1, lny + 1)
                    push!(pr.lumdeps_in[slot], q)
                    push!(reqs, _mp_irecv!(q, r, _pic_sliced_tag(pr.pair, code)))
                    lum_received += 1
                end
            end
        end
        _mp_wait_all(reqs, :wait_lum_deposits)
        for pr in pairs
            pr.bad && continue
            rank == pr.coord || continue
            @inbounds lum_parts[pr.p] = _pic_sliced_overlap(
                _pic_sliced_lum!(sc, lnx + 1, lny + 1), _pic_sliced_lum!(sc, lnx + 1, lny + 1),
                pr.lumdeps_in[1], pr.lumdeps_in[2], pr.lummesh, klum, lnx, lny, T)
        end
    end
    _record_execution!(:pic_slice_exchange, CPUThreadsBackend,
                       (partials_sent=partials_sent, partials_received=partials_received,
                        potentials_sent=potentials_sent, potentials_received=potentials_received,
                        lum_sent=lum_sent, lum_received=lum_received, messages=messages,
                        pairs_coordinated=pairs_coordinated, planes_solved=planes_solved,
                        # A batch is a barrier here: nothing of the next batch
                        # starts before this one is through.
                        cross_batch_starts=0, batches_in_flight_max=1,
                        max_in_flight=maximum(length, batches; init=0),
                        wait_calls=0, wait_ns=0, scans=0, high_planes=0,
                        schedule=:batched, ranks=P))
    return nbad
end

# --- the dataflow loop (multi-process step 4e) ---------------------------------
#
# The batched loop above walks every pair of a wavefront batch through the
# same stage at the same time, so a rank waits at each stage for the slowest
# member of the batch and idles whenever its own pairs are done. Nothing in
# the physics asks for that: a pair depends only on its two slices' PREVIOUS
# pairs, so each rank can instead run an event loop -- scan its pairs in the
# collision order, run every stage whose receives have arrived, and block on
# the union of what is outstanding only when a whole scan ran nothing.
#
# The stages, their messages, their tags and every number they compute are the
# batched loop's (the leaves above are shared), so the two loops are
# bit-identical; `batch_mode = :sequential` keeps the batched loop and the
# launcher child pins the two against each other at every rank count.
#
# Three rules make it safe:
#
#  * **The gate** is the collision order, not index arithmetic. A pair may
#    start once the pair BEFORE it on each of its slices (among the non-empty
#    pairs, in `order`) has kicked. For ascending slice centres the collision
#    time `-(c1+c2)/2` puts the largest `j` first, so slice `i`'s predecessor
#    of `(i, j)` is `(i, j+1)`, not `(i, j-1)` -- the 4e review's finding, and
#    the reason this is derived from `order` and never computed from indices.
#  * **A send buffer belongs to its send** until MPI says the send completed:
#    a pair returns its buffers to the free lists only after `_mp_test_all` on
#    its send list is true. Under the batched loop the per-stage `_mp_wait_all`
#    covered that; here nothing else does, and a plane reused early would
#    corrupt a peer's charge silently.
#  * **A pair that meets a non-finite extent releases its slices anyway** --
#    it marks itself done without kicking, exactly as the batched loop skips
#    it, so its successors run and the collide reaches the count that makes
#    every rank throw. Under dataflow a bad pair that simply stopped would
#    hang its slices instead.

"""
Which loop the slice-aligned collide runs, for measurement and for the pin
that holds the two to the same bits: `:auto` (the schedule decides --
`:wavefront` runs the dataflow loop, `:sequential` the batched one),
`:dataflow`, or `:batched`. NOT a solver keyword: one keyword means one thing
everywhere, and this selects an implementation of the same physics, not a
configuration of it.
"""
const _PIC_SLICED_LOOP = Base.ScopedValues.ScopedValue{Symbol}(:auto)

const _PIC_DF_ORIGINS = 1
const _PIC_DF_RECORDS = 2
const _PIC_DF_REDUCE = 3
const _PIC_DF_GRIDS = 4
const _PIC_DF_DEPOSIT = 5
const _PIC_DF_SOLVE = 6
const _PIC_DF_KICK = 7
const _PIC_DF_LUMEXT = 8
const _PIC_DF_LUMMESH = 9
const _PIC_DF_LUMDEP = 10
const _PIC_DF_LUMFOLD = 11
const _PIC_DF_DONE = 12
const _PIC_DF_STAGE_NAMES = (:wait_origins, :wait_records, :wait_reduced, :wait_grids,
                             :wait_deposits, :wait_solve, :wait_potentials, :wait_lum_extents,
                             :wait_lum_mesh, :wait_lum_deposits, :wait_lum_fold, :wait_done)
# The relay stages: a rank serves these before its own deposits and kicks, so
# the pairs waiting on it are not held behind a long stage of its own.
const _PIC_DF_RELAY = (_PIC_DF_REDUCE, _PIC_DF_GRIDS, _PIC_DF_SOLVE, _PIC_DF_LUMMESH,
                       _PIC_DF_LUMFOLD)
# The origin's codes live INSIDE the pair's tag space (the 4e review: a
# separate band collided with the pair band from a few hundred pairs on).
const _PIC_TAG_ORIGIN1 = 24
const _PIC_TAG_ORIGIN2 = 25
const _PIC_TAG_CODES = 32

"""Free lists for the dataflow loop, by shape: a pair takes what it needs and
gives it all back when its receives are consumed and its sends complete."""
mutable struct _PICDataflowPool{T}
    planes::Vector{Matrix{T}}
    lums::Vector{Matrix{T}}
    fields::Vector{_PICFieldWorkspace{T}}
    recs::Dict{Int,Vector{Vector{T}}}
    virts::Vector{Vector{T}}
    nx::Int
    ny::Int
    lnx::Int
    lny::Int
    live_planes::Int
    high_planes::Int
end
_PICDataflowPool{T}(nx, ny, lnx, lny) where {T} =
    _PICDataflowPool{T}(Matrix{T}[], Matrix{T}[], _PICFieldWorkspace{T}[],
                        Dict{Int,Vector{Vector{T}}}(), Vector{T}[], nx, ny, lnx, lny, 0, 0)

function _pic_df_pool(::Type{T}, holder::Base.RefValue{Any}, nx, ny, lnx, lny) where {T}
    pool = holder[]
    if pool isa _PICDataflowPool{T} && pool.nx == nx && pool.ny == ny &&
       pool.lnx == lnx && pool.lny == lny
        return pool
    end
    fresh = _PICDataflowPool{T}(nx, ny, lnx, lny)
    holder[] = fresh
    return fresh
end

function _pic_df_plane!(pool::_PICDataflowPool{T}) where {T}
    pool.live_planes += 1
    pool.high_planes = max(pool.high_planes, pool.live_planes)
    isempty(pool.planes) && return zeros(T, pool.nx, pool.ny)
    return pop!(pool.planes)
end
_pic_df_give_plane!(pool::_PICDataflowPool{T}, A::Matrix{T}) where {T} =
    (pool.live_planes -= 1; push!(pool.planes, A); nothing)
_pic_df_lum!(pool::_PICDataflowPool{T}) where {T} =
    isempty(pool.lums) ? zeros(T, pool.lnx + 1, pool.lny + 1) : pop!(pool.lums)
_pic_df_field!(pool::_PICDataflowPool{T}) where {T} =
    isempty(pool.fields) ?
        _PICFieldWorkspace(zeros(T, 0, 0), zeros(T, pool.nx, pool.ny), zeros(T, pool.nx, pool.ny)) :
        pop!(pool.fields)
_pic_df_virt!(pool::_PICDataflowPool{T}) where {T} =
    isempty(pool.virts) ? T[] : pop!(pool.virts)
function _pic_df_rec!(pool::_PICDataflowPool{T}, n::Int) where {T}
    free = get!(() -> Vector{T}[], pool.recs, n)
    v = isempty(free) ? zeros(T, n) : pop!(free)
    fill!(v, zero(T))
    return v
end

"""What the dataflow loop counted, in a struct because its event loop reads
these outside the closure that writes them."""
mutable struct _PICDataflowCounters
    nbad::Int
    partials_sent::Int
    partials_received::Int
    potentials_sent::Int
    potentials_received::Int
    lum_sent::Int
    lum_received::Int
    messages::Int
    pairs_coordinated::Int
    planes_solved::Int
    cross_batch_starts::Int
    batches_in_flight_max::Int
    max_in_flight::Int
    inflight::Int
end
_PICDataflowCounters() = _PICDataflowCounters(0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)

"""One pair on this rank under the dataflow loop: its roles, its gate, the
stage it will run next, its per-stage receives, its outstanding sends, and
every buffer it holds."""
mutable struct _PICDataflowPair{T,R}
    p::Int
    i::Int
    j::Int
    pair::Int
    batch::Int
    in1::Bool
    in2::Bool
    coord::Int
    owner::NTuple{2,Int}
    param1::NamedTuple{(:weight, :lb, :center, :rb),NTuple{4,T}}
    param2::NamedTuple{(:weight, :lb, :center, :rb),NTuple{4,T}}
    gate1::Int
    gate2::Int
    stage::Int
    bad::Bool
    retired::Bool
    recv::Vector{Vector{R}}
    sends::Vector{R}
    origin1::Union{Nothing,Vector{T}}
    origin2::Union{Nothing,Vector{T}}
    rec1::Union{Nothing,Vector{T}}
    rec2::Union{Nothing,Vector{T}}
    recs_in::Vector{Vector{T}}
    reduced::Union{Nothing,Vector{T}}
    reduced_in::Vector{Union{Nothing,Vector{T}}}
    grids_out::Vector{Union{Nothing,Vector{T}}}
    grids_in::Vector{Union{Nothing,Vector{T}}}
    owned::Vector{Any}
    partials_in::NTuple{2,Vector{Vector{Matrix{T}}}}
    potentials_in::NTuple{2,Vector{Matrix{T}}}
    vx1::Vector{T}
    vy1::Vector{T}
    vx2::Vector{T}
    vy2::Vector{T}
    lumexts_in::Vector{Vector{T}}
    lummesh::Union{Nothing,Vector{T}}
    lumdeps_in::NTuple{2,Vector{Matrix{T}}}
    took_planes::Vector{Matrix{T}}
    took_lums::Vector{Matrix{T}}
    took_fields::Vector{_PICFieldWorkspace{T}}
    took_recs::Vector{Vector{T}}
    took_virts::Vector{Vector{T}}
end

function _pic_df_pair(::Type{T}, ::Type{R}, p, i, j, ns2, batch, in1, in2, coord, owner,
                      param1, param2) where {T,R}
    return _PICDataflowPair{T,R}(
        p, i, j, (i - 1) * ns2 + j, batch, in1, in2, coord, owner, param1, param2,
        0, 0, _PIC_DF_ORIGINS, false, false,
        [R[] for _ in 1:_PIC_DF_DONE], R[],
        nothing, nothing, nothing, nothing, Vector{T}[], nothing,
        Union{Nothing,Vector{T}}[nothing, nothing],
        Union{Nothing,Vector{T}}[nothing, nothing],
        Union{Nothing,Vector{T}}[nothing, nothing],
        Any[nothing, nothing],
        (Vector{Matrix{T}}[], Vector{Matrix{T}}[]), (Matrix{T}[], Matrix{T}[]),
        T[], T[], T[], T[], Vector{T}[], nothing, (Matrix{T}[], Matrix{T}[]),
        Matrix{T}[], Matrix{T}[], _PICFieldWorkspace{T}[], Vector{T}[], Vector{T}[])
end

_pic_df_take_rec!(pr::_PICDataflowPair{T}, pool, n::Int) where {T} =
    (v = _pic_df_rec!(pool, n); push!(pr.took_recs, v); v)
_pic_df_take_plane!(pr::_PICDataflowPair{T}, pool) where {T} =
    (A = _pic_df_plane!(pool); push!(pr.took_planes, A); A)
_pic_df_take_lum!(pr::_PICDataflowPair{T}, pool) where {T} =
    (A = _pic_df_lum!(pool); push!(pr.took_lums, A); A)
_pic_df_take_field!(pr::_PICDataflowPair{T}, pool) where {T} =
    (f = _pic_df_field!(pool); push!(pr.took_fields, f); f)
_pic_df_take_virt!(pr::_PICDataflowPair{T}, pool) where {T} =
    (v = _pic_df_virt!(pool); push!(pr.took_virts, v); v)

"""Give a finished pair's buffers back. Called only once its sends have
completed, so no buffer is handed out while MPI may still be reading it."""
function _pic_df_retire!(pr::_PICDataflowPair{T}, pool::_PICDataflowPool{T}) where {T}
    for A in pr.took_planes
        _pic_df_give_plane!(pool, A)
    end
    append!(pool.lums, pr.took_lums)
    append!(pool.fields, pr.took_fields)
    for v in pr.took_recs
        push!(get!(() -> Vector{T}[], pool.recs, length(v)), v)
    end
    append!(pool.virts, pr.took_virts)
    empty!(pr.took_planes); empty!(pr.took_lums); empty!(pr.took_fields)
    empty!(pr.took_recs); empty!(pr.took_virts)
    pr.retired = true
    return nothing
end

"""
For each slice of each beam, the previous non-empty pair in the collision
order -- the pair whose kick must land before the next one reads the slice.
Returned as two maps from pair position to pair position (0 = none).
"""
function _pic_df_predecessors(order, pair_pos, counts1::Vector{Int}, counts2::Vector{Int})
    prev1 = Dict{Int,Int}()
    prev2 = Dict{Int,Int}()
    last1 = zeros(Int, length(counts1))
    last2 = zeros(Int, length(counts2))
    for entry in order
        i = Int(entry[2]); j = Int(entry[3])
        (counts1[i] == 0 || counts2[j] == 0) && continue
        p = pair_pos[(i, j)]
        prev1[p] = last1[i]
        prev2[p] = last2[j]
        last1[i] = p
        last2[j] = p
    end
    return prev1, prev2
end

"""
The slice-aligned collide under the dataflow loop. Same stages, same
arithmetic and same messages as `_pic_collide_sliced!`; only when a rank runs
them differs.
"""
function _pic_collide_dataflow!(sb1::_PICSlicedBeam{T}, sb2::_PICSlicedBeam{T}, order,
                                pair_pos, batch_of, lum_parts, ran, solver,
                                slices1, slices2, workspace::_PICCPUWorkspace, green_cache,
                                pool::_PICDataflowPool{T}, kbb1, kbb2, klum,
                                compute_luminosity::Bool) where {T}
    pic = _sliced_pic(solver)
    P = _mp_nranks()
    rank = _mp_rank()
    ns1 = length(sb1.layout.counts)
    ns2 = length(sb2.layout.counts)
    nx, ny = pic.grid
    lnx, lny = _pic_luminosity_grid(pic)
    nplanes = _pic_quadratic_slice(pic) ? 3 : 2
    origins = _sliced_needs_origin(solver)
    R = eltype(_mp_requests())
    prev1, prev2 = _pic_df_predecessors(order, pair_pos, sb1.layout.counts, sb2.layout.counts)
    # This rank's pairs, in the collision order, with the position of each in
    # this list so a gate is a local index.
    pairs = _PICDataflowPair{T,R}[]
    index_of = Dict{Int,Int}()
    for entry in order
        i = Int(entry[2]); j = Int(entry[3])
        p = pair_pos[(i, j)]
        if sb1.layout.counts[i] == 0 || sb2.layout.counts[j] == 0
            ran[p] = false
            continue
        end
        ran[p] = true
        g1 = sb1.layout.groups[i]; g2 = sb2.layout.groups[j]
        in1 = rank in g1; in2 = rank in g2
        coord = first(g1)
        b, q = batch_of[p]      # the wavefront batch, and the position that deals its owners
        owner = ((2 * (q - 1)) % P, (2 * (q - 1) + 1) % P)
        (in1 || in2 || rank == coord || rank == owner[1] || rank == owner[2]) || continue
        param1 = (weight=T(slices1.weight[i]), lb=T(slices1.boundary[i]),
                  center=T(slices1.center[i]), rb=T(slices1.boundary[i + 1]))
        param2 = (weight=T(slices2.weight[j]), lb=T(slices2.boundary[j]),
                  center=T(slices2.center[j]), rb=T(slices2.boundary[j + 1]))
        push!(pairs, _pic_df_pair(T, R, p, i, j, ns2, b, in1, in2, coord, owner, param1, param2))
        index_of[p] = length(pairs)
    end
    for pr in pairs
        pr.in1 && (pr.gate1 = get(index_of, get(prev1, pr.p, 0), 0))
        pr.in2 && (pr.gate2 = get(index_of, get(prev2, pr.p, 0), 0))
    end
    npairs_all = ns1 * ns2
    _mp_check_tag_bound(_pic_sliced_tag(npairs_all, _PIC_TAG_CODES))
    # In a struct, not as locals: `run_stage!` below is a closure and every
    # one of these is assigned inside it and read outside, which makes each a
    # `Core.Box` (the permanent lowered-code sweep names them).
    c = _PICDataflowCounters()
    wait_calls = 0; wait_ns = 0; scans = 0
    live = Set{Int}()          # batch indices of pairs in flight on this rank

    ready(pr) = _mp_test_all(pr.recv[pr.stage])
    gated(pr) = (pr.gate1 != 0 && pairs[pr.gate1].stage <= _PIC_DF_KICK) ||
                (pr.gate2 != 0 && pairs[pr.gate2].stage <= _PIC_DF_KICK)

    function run_stage!(pr)
        s = pr.stage
        g1 = sb1.layout.groups[pr.i]; g2 = sb2.layout.groups[pr.j]
        if s == _PIC_DF_ORIGINS
            # A pair enters flight here: the counters read the frontier.
            if !isempty(live) && !(pr.batch in live)
                c.cross_batch_starts += 1
            end
            push!(live, pr.batch)
            c.inflight += 1
            c.max_in_flight = max(c.max_in_flight, c.inflight)
            c.batches_in_flight_max = max(c.batches_in_flight_max, length(live))
            if origins
                for (sb, code, s_idx, in_group) in ((sb1, _PIC_TAG_ORIGIN1, pr.i, pr.in1),
                                                    (sb2, _PIC_TAG_ORIGIN2, pr.j, pr.in2))
                    in_group || continue
                    group = sb.layout.groups[s_idx]
                    v = _pic_df_take_rec!(pr, pool, 5)
                    code == _PIC_TAG_ORIGIN1 ? (pr.origin1 = v) : (pr.origin2 = v)
                    st = sb.states[s_idx]
                    if rank == first(group)
                        if !isempty(st.x)
                            v[1] = st.x[1]; v[2] = st.px[1]; v[3] = st.y[1]
                            v[4] = st.py[1]; v[5] = st.z[1]
                        end
                        for r in group
                            r == rank && continue
                            push!(pr.sends, _mp_isend(v, r, _pic_sliced_tag(pr.pair, code)))
                            c.messages += 1
                        end
                    else
                        push!(pr.recv[_PIC_DF_RECORDS],
                              _mp_irecv!(v, first(group), _pic_sliced_tag(pr.pair, code)))
                    end
                end
            end
            pr.stage = _PIC_DF_RECORDS
        elseif s == _PIC_DF_RECORDS
            if pr.in1
                pr.rec1 = _pic_sliced_record(_pic_df_take_rec!(pr, pool, _sliced_record_len(solver)),
                                             solver, sb1.states[pr.i], pr.param1, pr.param2,
                                             origins ? pr.origin1 : nothing)
                push!(pr.sends, _mp_isend(pr.rec1, pr.coord,
                                          _pic_sliced_tag(pr.pair, _PIC_TAG_RECORD1)))
                c.messages += 1
            end
            if pr.in2
                pr.rec2 = _pic_sliced_record(_pic_df_take_rec!(pr, pool, _sliced_record_len(solver)),
                                             solver, sb2.states[pr.j], pr.param2, pr.param1,
                                             origins ? pr.origin2 : nothing)
                push!(pr.sends, _mp_isend(pr.rec2, pr.coord,
                                          _pic_sliced_tag(pr.pair, _PIC_TAG_RECORD2)))
                c.messages += 1
            end
            if rank == pr.coord
                c.pairs_coordinated += 1
                for r in g1
                    v = _pic_df_take_rec!(pr, pool, _sliced_record_len(solver))
                    push!(pr.recs_in, v)
                    push!(pr.recv[_PIC_DF_REDUCE],
                          _mp_irecv!(v, r, _pic_sliced_tag(pr.pair, _PIC_TAG_RECORD1)))
                end
                for r in g2
                    v = _pic_df_take_rec!(pr, pool, _sliced_record_len(solver))
                    push!(pr.recs_in, v)
                    push!(pr.recv[_PIC_DF_REDUCE],
                          _mp_irecv!(v, r, _pic_sliced_tag(pr.pair, _PIC_TAG_RECORD2)))
                end
            end
            for d in 1:2
                if rank == pr.owner[d]
                    v = _pic_df_take_rec!(pr, pool, _sliced_reduced_len(solver))
                    pr.reduced_in[d] = v
                    push!(pr.recv[_PIC_DF_GRIDS],
                          _mp_irecv!(v, pr.coord, _pic_sliced_tag(pr.pair, _PIC_TAG_REDUCED + d - 1)))
                end
                if pr.in1 || pr.in2
                    v = _pic_df_take_rec!(pr, pool, _sliced_grids_len(solver))
                    pr.grids_in[d] = v
                    push!(pr.recv[_PIC_DF_DEPOSIT],
                          _mp_irecv!(v, pr.owner[d], _pic_sliced_tag(pr.pair, _PIC_TAG_GRIDS + d - 1)))
                end
            end
            pr.stage = _PIC_DF_REDUCE
        elseif s == _PIC_DF_REDUCE
            if rank == pr.coord
                n1 = length(g1)
                pr.reduced = _pic_sliced_reduce(
                    _pic_df_take_rec!(pr, pool, _sliced_reduced_len(solver)), solver,
                    view(pr.recs_in, 1:n1), view(pr.recs_in, (n1 + 1):length(pr.recs_in)))
                for d in 1:2
                    push!(pr.sends, _mp_isend(pr.reduced, pr.owner[d],
                                              _pic_sliced_tag(pr.pair, _PIC_TAG_REDUCED + d - 1)))
                    c.messages += 1
                end
            end
            pr.stage = _PIC_DF_GRIDS
        elseif s == _PIC_DF_GRIDS
            members = _pic_sliced_members(g1, g2)
            for d in 1:2
                rank == pr.owner[d] || continue
                red = pr.reduced_in[d]
                g = _pic_df_take_rec!(pr, pool, _sliced_grids_len(solver))
                pr.owned[d] = _sliced_owner_grids!(g, solver, T, red, d, pr.param1,
                                                   pr.param2, workspace, green_cache,
                                                   (pr.i, pr.j, d))
                pr.grids_out[d] = g
                for r in members
                    push!(pr.sends, _mp_isend(g, r, _pic_sliced_tag(pr.pair, _PIC_TAG_GRIDS + d - 1)))
                    c.messages += 1
                end
                # The source group's partials, posted with the grids that ask
                # for them: a stage early, so the charge has somewhere to land
                # the moment it is deposited.
                if pr.owned[d] !== nothing
                    src_group = d == 1 ? g1 : g2
                    for m in 1:nplanes
                        got = Matrix{T}[]
                        for r in src_group
                            plane = _pic_df_take_plane!(pr, pool)
                            push!(got, plane)
                            push!(pr.recv[_PIC_DF_SOLVE],
                                  _mp_irecv!(plane, r, _pic_sliced_tag(
                                      pr.pair, _PIC_TAG_PARTIAL + 3 * (d - 1) + m - 1)))
                            c.partials_received += 1
                        end
                        push!(pr.partials_in[d], got)
                    end
                end
            end
            pr.stage = _PIC_DF_DEPOSIT
        elseif s == _PIC_DF_DEPOSIT
            if pr.in1 || pr.in2
                pr.bad = pr.grids_in[1][1] > 0 || pr.grids_in[2][1] > 0
            elseif pr.owned[1] === nothing && pr.owned[2] === nothing
                pr.bad = true
            end
            if pr.bad
                # Release the slices without kicking (the batched loop's skip),
                # so the successors run and the collide reaches its count.
                c.nbad += 1
                pr.stage = _PIC_DF_DONE
                c.inflight -= 1
                return true
            end
            for d in 1:2
                as_source = d == 1 ? pr.in1 : pr.in2
                as_source || continue
                part = d == 1 ? sb1.states[pr.i] : sb2.states[pr.j]
                param_source = d == 1 ? pr.param1 : pr.param2
                param_field = d == 1 ? pr.param2 : pr.param1
                source_grid = _pic_sliced_grid_from(pr.grids_in[d], 1)
                planes = [_pic_df_take_plane!(pr, pool) for _ in 1:nplanes]
                _pic_sliced_deposit!(planes, pic, part, param_source, param_field,
                                     source_grid, workspace, T)
                for m in 1:nplanes
                    push!(pr.sends, _mp_isend(planes[m], pr.owner[d], _pic_sliced_tag(
                        pr.pair, _PIC_TAG_PARTIAL + 3 * (d - 1) + m - 1)))
                    c.partials_sent += 1
                end
                vx = _pic_df_take_virt!(pr, pool); vy = _pic_df_take_virt!(pr, pool)
                d == 1 ? (pr.vx1 = vx; pr.vy1 = vy) : (pr.vx2 = vx; pr.vy2 = vy)
                _pic_sliced_virtual!(vx, vy, part, param_source, param_field, T)
            end
            for d in 1:2
                as_field = d == 1 ? pr.in2 : pr.in1
                as_field || continue
                for m in 1:nplanes
                    phi = _pic_df_take_plane!(pr, pool)
                    push!(pr.potentials_in[d], phi)
                    push!(pr.recv[_PIC_DF_KICK], _mp_irecv!(phi, pr.owner[d], _pic_sliced_tag(
                        pr.pair, _PIC_TAG_POTENTIAL + 3 * (d - 1) + m - 1)))
                    c.potentials_received += 1
                end
            end
            pr.stage = _PIC_DF_SOLVE
        elseif s == _PIC_DF_SOLVE
            for d in 1:2
                rank == pr.owner[d] || continue
                owned = pr.owned[d]
                owned === nothing && continue
                _, _, green_fft = owned
                field_group = d == 1 ? g2 : g1
                for m in 1:nplanes
                    phi = _sliced_solve_plane!(_pic_df_take_plane!(pr, pool), solver,
                                               pr.partials_in[d][m], green_fft,
                                               workspace, nx, ny, m, pr.grids_out[d], T)
                    c.planes_solved += 1
                    for r in field_group
                        push!(pr.sends, _mp_isend(phi, r, _pic_sliced_tag(
                            pr.pair, _PIC_TAG_POTENTIAL + 3 * (d - 1) + m - 1)))
                        c.potentials_sent += 1
                    end
                end
            end
            pr.stage = _PIC_DF_KICK
        elseif s == _PIC_DF_KICK
            for d in 1:2
                as_field = d == 1 ? pr.in2 : pr.in1
                as_field || continue
                field = d == 1 ? sb2.states[pr.j] : sb1.states[pr.i]
                param_source = d == 1 ? pr.param1 : pr.param2
                param_field = d == 1 ? pr.param2 : pr.param1
                kbb = d == 1 ? kbb2 : kbb1
                source_grid = _pic_sliced_grid_from(pr.grids_in[d], 1)
                field_grid = _pic_sliced_grid_from(pr.grids_in[d], 5)
                fields = [_pic_df_take_field!(pr, pool) for _ in 1:nplanes]
                _sliced_kick!(fields, solver, field, pr.potentials_in[d],
                              source_grid, field_grid, param_source, param_field,
                              kbb, workspace, pr.grids_in[d], T)
            end
            pr.stage = compute_luminosity ? _PIC_DF_LUMEXT : _PIC_DF_DONE
            pr.stage == _PIC_DF_DONE && (c.inflight -= 1)
        elseif s == _PIC_DF_LUMEXT
            for (as, vx, vy, code) in ((pr.in1, pr.vx1, pr.vy1, _PIC_TAG_LUMEXT1),
                                       (pr.in2, pr.vx2, pr.vy2, _PIC_TAG_LUMEXT2))
                as || continue
                v = _pic_df_take_rec!(pr, pool, 4)
                v[1] = -_pic_extremum(minimum, vx, T(Inf)); v[2] = _pic_extremum(maximum, vx, T(-Inf))
                v[3] = -_pic_extremum(minimum, vy, T(Inf)); v[4] = _pic_extremum(maximum, vy, T(-Inf))
                push!(pr.sends, _mp_isend(v, pr.coord, _pic_sliced_tag(pr.pair, code)))
                c.messages += 1
            end
            if rank == pr.coord
                for (g, code) in ((g1, _PIC_TAG_LUMEXT1), (g2, _PIC_TAG_LUMEXT2)), r in g
                    v = _pic_df_take_rec!(pr, pool, 4)
                    push!(pr.lumexts_in, v)
                    push!(pr.recv[_PIC_DF_LUMMESH],
                          _mp_irecv!(v, r, _pic_sliced_tag(pr.pair, code)))
                end
            end
            if pr.in1 || pr.in2
                mv = _pic_df_take_rec!(pr, pool, 6)
                pr.lummesh = mv
                push!(pr.recv[_PIC_DF_LUMDEP],
                      _mp_irecv!(mv, pr.coord, _pic_sliced_tag(pr.pair, _PIC_TAG_LUMMESH)))
            end
            pr.stage = _PIC_DF_LUMMESH
        elseif s == _PIC_DF_LUMMESH
            if rank == pr.coord
                xmin = T(Inf); xmax = T(-Inf); ymin = T(Inf); ymax = T(-Inf)
                for v in pr.lumexts_in
                    xmin = min(xmin, -v[1]); xmax = max(xmax, v[2])
                    ymin = min(ymin, -v[3]); ymax = max(ymax, v[4])
                end
                mesh = _pic_luminosity_mesh(pic, T, xmin, xmax, ymin, ymax)
                mv = _pic_df_take_rec!(pr, pool, 6)
                mv[1] = mesh.xmin; mv[2] = mesh.ymin; mv[3] = mesh.hx; mv[4] = mesh.hy
                mv[5] = mesh.hxi; mv[6] = mesh.hyi
                rank in g1 || rank in g2 || (pr.lummesh = mv)
                for r in _pic_sliced_members(g1, g2)
                    push!(pr.sends, _mp_isend(mv, r, _pic_sliced_tag(pr.pair, _PIC_TAG_LUMMESH)))
                    c.messages += 1
                end
                for (g, code, slot) in ((g1, _PIC_TAG_LUMDEP1, 1), (g2, _PIC_TAG_LUMDEP2, 2)), r in g
                    q = _pic_df_take_lum!(pr, pool)
                    push!(pr.lumdeps_in[slot], q)
                    push!(pr.recv[_PIC_DF_LUMFOLD],
                          _mp_irecv!(q, r, _pic_sliced_tag(pr.pair, code)))
                    c.lum_received += 1
                end
            end
            pr.stage = _PIC_DF_LUMDEP
        elseif s == _PIC_DF_LUMDEP
            method = _pic_luminosity_deposit_method(pic)
            mv = pr.lummesh
            for (as, vx, vy, code) in ((pr.in1, pr.vx1, pr.vy1, _PIC_TAG_LUMDEP1),
                                       (pr.in2, pr.vx2, pr.vy2, _PIC_TAG_LUMDEP2))
                as || continue
                q = _pic_df_take_lum!(pr, pool)
                fill!(q, zero(T))
                _pic_deposit!(q, method, vx, vy, mv[1], mv[2], mv[3], mv[4], lnx + 1, lny + 1)
                push!(pr.sends, _mp_isend(q, pr.coord, _pic_sliced_tag(pr.pair, code)))
                c.lum_sent += 1
            end
            pr.stage = _PIC_DF_LUMFOLD
        elseif s == _PIC_DF_LUMFOLD
            if rank == pr.coord
                @inbounds lum_parts[pr.p] = _pic_sliced_overlap(
                    _pic_df_take_lum!(pr, pool), _pic_df_take_lum!(pr, pool),
                    pr.lumdeps_in[1], pr.lumdeps_in[2], pr.lummesh, klum, lnx, lny, T)
            end
            pr.stage = _PIC_DF_DONE
            c.inflight -= 1
        end
        return true
    end

    remaining = length(pairs)
    while remaining > 0
        scans += 1
        ran_any = false
        # Relay duties first (a coordinator's fold, an owner's grids and
        # solves, the luminosity folds), then this rank's own particle work:
        # a pair waiting on this rank is not held behind a long deposit.
        for relay in (true, false)
            for pr in pairs
                pr.stage == _PIC_DF_DONE && continue
                (pr.stage in _PIC_DF_RELAY) == relay || continue
                pr.stage == _PIC_DF_ORIGINS && gated(pr) && continue
                ready(pr) || continue
                run_stage!(pr)
                ran_any = true
                pr.stage == _PIC_DF_DONE && (remaining -= 1)
            end
        end
        # Buffers go back only once the sends that read them have completed.
        for pr in pairs
            (pr.stage == _PIC_DF_DONE && !pr.retired && _mp_test_all(pr.sends)) &&
                _pic_df_retire!(pr, pool)
        end
        ran_any && continue
        remaining == 0 && break
        # Nothing ran: block on everything outstanding, whichever arrives.
        union = _mp_requests()
        stage = _PIC_DF_DONE
        for pr in pairs
            pr.stage == _PIC_DF_DONE && continue
            isempty(pr.recv[pr.stage]) && continue   # gated, not waiting on a message
            append!(union, pr.recv[pr.stage])
            stage = min(stage, pr.stage)
        end
        isempty(union) && error(
            "the PIC dataflow loop has $(remaining) pair(s) to run and nothing outstanding: " *
            "the first is pair $(first(pr.p for pr in pairs if pr.stage != _PIC_DF_DONE)) " *
            "at stage $(_PIC_DF_STAGE_NAMES[first(pr.stage for pr in pairs if pr.stage != _PIC_DF_DONE)])")
        t0 = time_ns()
        _mp_wait_any(union, _PIC_DF_STAGE_NAMES[stage])
        wait_ns += Int(time_ns() - t0)
        wait_calls += 1
    end
    # Every send drained before the buffers are handed back to the next collide.
    for pr in pairs
        pr.retired || (_mp_wait_all(pr.sends, :wait_sends); _pic_df_retire!(pr, pool))
    end
    _record_execution!(:pic_slice_exchange, CPUThreadsBackend,
                       (partials_sent=c.partials_sent, partials_received=c.partials_received,
                        potentials_sent=c.potentials_sent, potentials_received=c.potentials_received,
                        lum_sent=c.lum_sent, lum_received=c.lum_received, messages=c.messages,
                        pairs_coordinated=c.pairs_coordinated, planes_solved=c.planes_solved,
                        cross_batch_starts=c.cross_batch_starts,
                        batches_in_flight_max=c.batches_in_flight_max,
                        max_in_flight=c.max_in_flight, wait_calls=wait_calls,
                        wait_ns=wait_ns, scans=scans, high_planes=pool.high_planes,
                        schedule=:dataflow, ranks=P))
    return c.nbad
end

"""
    _sliced_collide!(solver, beam1, beam2, ...) -> nothing

The slice-aligned collide's transport, shared by every solver that collides
slice against slice: the layout, the two migrations, the owner deal, the
choice of loop, the receipts, the luminosity all-sum and the non-finite
verdict. What a solver contributes is its record, what its owner makes of
the folded record, and the three leaves that touch particles -- all
dispatched on the solver (see `_sliced_record_len` and its neighbours).
"""
function _sliced_collide!(solver, beam1::Beam, beam2::Beam, slices1, slices2, order,
                          npairs::Int, pair_pos, lum_parts, ran, plan1, plan2,
                          workspaces, green_cache, kbb1, kbb2, klum,
                          compute_luminosity::Bool, requested::Symbol,
                          sliced_scratch::Base.RefValue{Any},
                          sliced_pool_ref::Base.RefValue{Any},
                          sliced_migration_ref::Base.RefValue{Any}, ::Type{T}) where {T}
    pic = _sliced_pic(solver)
    # ONE assignment each: the scoped-value closure below captures these
    # names, and a second assignment would box them (the lowered sweep).
    scratch = let held = sliced_scratch[]
        held isa _PICSlicedScratch{T} ? held : (sliced_scratch[] = _PICSlicedScratch{T}())
    end
    sliced_pool = sliced_pool_ref
    sliced_migration = sliced_migration_ref
    P = _mp_nranks()
    layout1 = _pic_sliced_layout(plan1.counts, P)
    layout2 = _pic_sliced_layout(plan2.counts, P)
    mig1, mig2 = _pic_migration_scratch(T, sliced_migration)
    sb1, sb2 = _pic_sliced_migrate_pair_in(beam1.rep, slices1, layout1,
                                          beam2.rep, slices2, layout2, mig1, mig2, T)
    # `sliced_batches`, not `batches`: the per-pair branch below assigns
    # `batches` too, and one name assigned in two places and captured by
    # the closure below is a `Core.Box` (the lowered-code sweep).
    batching = _pic_batching_requested(pic) && npairs > 1
    sliced_batches = batching ? collision_pair_batches(slices1, slices2) :
                                [[(i=Int(entry[2]), j=Int(entry[3]))] for entry in order]
    # Each pair's batch and its position in that batch's canonical order:
    # the position deals the plane owners (the same deal both loops use),
    # the batch index is what the dataflow loop's overlap counters read.
    deal_of = Dict{Int,Tuple{Int,Int}}()
    for (b, batch) in pairs(sliced_batches)
        for (q, (i, j)) in pairs(sort([(pr.i, pr.j) for pr in batch]))
            deal_of[pair_pos[(i, j)]] = (b, q)
        end
    end
    # `:wavefront` runs the dataflow loop (step 4e), `:sequential` the
    # batched one it grew from -- two loops, the same leaves, pinned
    # against each other by the launcher's `:sequential` arm.
    # `_PIC_SLICED_LOOP` overrides that for a measurement or a pin, so the
    # two can be timed on the same box at the same moment.
    #
    # WHICH loop, when the schedule leaves it open, is a measured rule
    # rather than a preference (step 4e, A/B at the production point on
    # one box, both loops interleaved). A pair may not start until each of
    # its slices has been kicked by the pair before it, so a rank holding
    # a WHOLE slice has its pairs on that slice strictly in series and
    # nothing to overlap: the dataflow loop then only adds a wake per hop,
    # and at sixteen ranks over fifteen slices it ran 1.8-2.1 s against
    # the batched loop's 0.83. Once a slice spans a group the picture
    # inverts -- each rank holds a fraction of the chain's work and owns
    # planes of pairs it is not a member of, so there is real independent
    # work between the hops, and at sixty-four ranks the dataflow loop ran
    # 0.40-0.77 s against 0.55-0.99. The rule is therefore the layout's:
    # groups wider than one rank get the dataflow loop.
    widest_group = max(maximum(length, layout1.groups; init=0),
                       maximum(length, layout2.groups; init=0))
    loop = _PIC_SLICED_LOOP[] !== :auto ? _PIC_SLICED_LOOP[] :
           !batching ? :batched :
           widest_group >= 2 ? :dataflow : :batched
    _record_execution!(:pic_pair_schedule, CPUThreadsBackend,
                       _pic_pair_schedule_receipt(
                           batch_mode=batching ? :wavefront : :sequential, requested=requested,
                           pairs=npairs, batches=length(sliced_batches),
                           widest_batch=maximum(length, sliced_batches; init=0),
                           pair_workers=1, inner_workers=_cpu_worker_count(),
                           ranks=P, exchange=:sliced, schedule=loop, device=false))
    for (which, sb) in ((1, sb1), (2, sb2))
        _record_execution!(:pic_slice_layout, CPUThreadsBackend,
                           (beam=which, groups=[length(g) for g in sb.layout.groups],
                            migrated_out=sb.migrated_out, migrated_in=sb.migrated_in,
                            ranks=P))
    end
    refusal_notes = String[]
    nbad = Base.ScopedValues.with(_PIC_MAP_WORKER_BUDGET => _cpu_worker_count(),
                                  _PIC_SLICED_REFUSAL_NOTES => refusal_notes) do
        if loop === :dataflow
            _pic_collide_dataflow!(sb1, sb2, order, pair_pos, deal_of, lum_parts, ran,
                                   solver, slices1, slices2, first(workspaces), green_cache,
                                   _pic_df_pool(T, sliced_pool, pic.grid...,
                                                _pic_luminosity_grid(pic)...),
                                   kbb1, kbb2, klum, compute_luminosity)
        else
            _pic_collide_sliced!(sb1, sb2, sliced_batches, order, pair_pos, lum_parts, ran,
                                 solver, slices1, slices2, first(workspaces), green_cache,
                                 scratch, kbb1, kbb2, klum, compute_luminosity)
        end
    end
    _pic_sliced_migrate_pair_out!(beam1.rep, sb1, beam2.rep, sb2, mig1)
    # The coordinators hold their pairs' values and everyone else zeros,
    # so the all-sum is exact and every rank folds the same vector below.
    _mp_allsum!(lum_parts)
    # The non-finite verdict, agreed once per collide: every rank throws
    # or none (the 4c rule), the pair's ranks having already skipped it.
    nbad_all = _mp_global_count(nbad)
    nbad_all > 0 && throw(ArgumentError(
        "PIC collide: $(nbad_all) slice pair(s) met a non-finite coordinate, or finite " *
        "extents whose Green table cannot be represented in $(T) " *
        "(this rank held $(nbad) of them); the run cannot continue." *
        (isempty(refusal_notes) ? "" : " On this rank: " * first(refusal_notes))))
    return nothing
end

