# Usage: julia --project=. validation/compare_rcc_kernel.jl /path/to/librccwbgt.so
# Compare the public C batch ABI with the Julia scalar diagnostics and both batch APIs.
using Dates, HeatStress, Libdl, Random

struct COutput
    status::Int32
    psych::Float64
    natural::Float64
    globe::Float64
    wbgt::Float64
end

function observations()
    rows = NTuple{8,Float64}[]
    for (lon, lat) in ((0, 0), (103.82, 1.35), (-105, 40), (151.21, -33.87), (180, 90)),
        date in (DateTime(2024, 2, 29), DateTime(2025, 6, 21), DateTime(2025, 12, 21)),
        hour in 0:23, ghi in (0, 0.49, 0.5, 30, 600, 1100), wind in (0, 0.15, 3)
        utc = date + Hour(hour) + Millisecond(123)
        push!(rows, (datetime2unix(utc), lat, lon, 30, 65, 995, wind, ghi))
    end
    for second in 0:1800
        utc = DateTime(2025, 3, 20, 6) + Second(second)
        push!(rows, (datetime2unix(utc), 0, 0, 29, 65, 1010, 2, 30))
    end
    for year in (1799, 1800, 2199, 2200), air in (-237.3, -237, 5.37, 40, 1e300),
        rh in (0, 10, 99.99999, 100, NaN), pressure in (0, 750, 1020)
        push!(rows, (datetime2unix(DateTime(year, 7, 1, 12)), 0, 0, air, rh, pressure, 2, 800))
    end
    rng = Xoshiro(20251203)
    for _ in 1:2048
        time = DateTime(2000) + Millisecond(rand(rng, 0:10^12))
        push!(rows, (datetime2unix(time), 180rand(rng)-90, 360rand(rng)-180, 75rand(rng)-30,
                     1+99rand(rng), 700+350rand(rng), 0.1+15rand(rng), 1200rand(rng)))
    end
    return rows
end

function compare(library)
    rows = observations()
    reference = Vector{COutput}(undef, length(rows))
    time, lat, lon, air, rh, pressure, wind, ghi = ntuple(i -> getindex.(rows, i), 8)
    # Round-trip the integral milliseconds used to generate these C timestamps.
    utc = DateTime(1970) .+ Millisecond.(round.(Int64, 1000 .* time))
    statuses = Dict(0=>:ok, 2=>:invalid_input, 3=>:numeric_error, 4=>:outside_model_domain)
    call_batch = dlsym(library, :rccwbgt_calculate_batch_v1)
    for (id, scalar, batch, mutate!) in (
        (0, rccd167l_wbgt, rccd167l_wbgt_batch, rccd167l_wbgt!),
        (1, rccd207_wbgt, rccd207_wbgt_batch, rccd207_wbgt!),
        (2, rcc_nws_wbgt, rcc_nws_wbgt_batch, rcc_nws_wbgt!),
    )
        status = ccall(call_batch, Int32, (Int32, Ptr{NTuple{8,Float64}}, Ptr{COutput}, Csize_t),
                       id, rows, reference, length(rows))
        @assert status == 0
        args = (air, rh, wind, utc, lon, lat)
        weather = (; ghi_w_m2=ghi, pressure_hpa=pressure, diagnostics=true)
        result = batch(args...; weather...)
        inplace = mutate!(similar(result.wbgt_c), similar(result.wbgt_c), similar(result.wbgt_c),
                          args...; weather...)
        largest = 0.0
        for (i, c) in enumerate(reference)
            d = scalar(air[i], rh[i], wind[i], utc[i], lon[i], lat[i];
                       ghi_w_m2=ghi[i], pressure_hpa=pressure[i], diagnostics=true)
            @assert d.status == statuses[c.status] (scalar, rows[i], d.status, c.status)
            for (observed, expected) in zip(values(d)[2:end], (c.psych, c.natural, c.globe, c.wbgt))
                if c.status == 0
                    delta = abs(observed - expected)
                    @assert delta <= 1e-8 (scalar, rows[i], observed, expected)
                    largest = max(largest, delta)
                else
                    @assert ismissing(observed) && isnan(expected)
                end
            end
            for field in keys(d)
                @assert isequal(getproperty(result, field)[i], getproperty(d, field))
                @assert isequal(getproperty(inplace, field)[i], getproperty(d, field))
            end
        end
        println(scalar, "  rows=", length(rows), "  max absolute difference (°C)=", largest)
    end
end

dlopen(compare, only(ARGS))
