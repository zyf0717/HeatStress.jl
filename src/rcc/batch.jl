function _rcc_batch_float_type(
    air,
    humidity,
    wind,
    longitude,
    latitude,
    ghi,
    pressure,
    partition::RadiationPartitionPolicy,
)
    T = promote_type(
        _batch_value_type(typeof(air)),
        _batch_value_type(typeof(humidity)),
        _batch_value_type(typeof(wind)),
        _batch_value_type(typeof(longitude)),
        _batch_value_type(typeof(latitude)),
        _batch_value_type(typeof(ghi)),
        _batch_value_type(typeof(pressure)),
        _batch_value_type(typeof(_partition_values(partition))),
    )
    return T === Union{} ? Float64 : T
end

function _prepare_rcc_batch(
    air::AbstractVector,
    humidity::AbstractVector,
    wind::AbstractVector,
    time::AbstractVector,
    longitude,
    latitude,
    ghi_w_m2,
    pressure_hpa,
    partition::RadiationPartitionPolicy,
    threaded::Bool,
)
    threaded && throw(ArgumentError(
        "threaded RCC batches are not enabled; profiling is required before opt-in",
    ))
    rows = _batch_rows(air, humidity, wind, time)
    _validate_numeric_vector(air, rows, :air_temperature_c; allow_missing = true)
    _validate_numeric_vector(
        humidity,
        rows,
        :relative_humidity_percent;
        allow_missing = true,
    )
    _validate_numeric_vector(wind, rows, :wind_speed_m_s; allow_missing = true)
    _validate_time_vector(time, rows, :time)
    _validate_optional_numeric_argument(longitude, rows, :longitude_deg)
    _validate_optional_numeric_argument(latitude, rows, :latitude_deg)
    _validate_optional_numeric_argument(ghi_w_m2, rows, :ghi_w_m2)
    _validate_optional_numeric_argument(pressure_hpa, rows, :pressure_hpa)
    _validate_partition(partition, rows)
    T = _rcc_batch_float_type(
        air,
        humidity,
        wind,
        longitude,
        latitude,
        ghi_w_m2,
        pressure_hpa,
        partition,
    )

    return rows, T
end

function _execute_rcc_batch!(
    combination::_RCCWBGTCombination,
    rows::Int,
    ::Type{T},
    wbgt_out::AbstractVector,
    wet_out::AbstractVector,
    globe_out::AbstractVector,
    air,
    humidity,
    wind,
    time,
    longitude,
    latitude,
    ghi_w_m2,
    pressure_hpa,
    partition,
    diagnostics::Bool,
) where {T<:AbstractFloat}
    diagnostic_outputs = diagnostics ?
        (Vector{Symbol}(undef, rows), Vector{Union{Missing,T}}(undef, rows)) : nothing
    for row in 1:rows
        status, psych, result = _rcc_row_from_time(
            combination,
            _at(air, row),
            _at(humidity, row),
            _at(wind, row),
            _at(time, row),
            _at(longitude, row),
            _at(latitude, row),
            _at(ghi_w_m2, row),
            _at(pressure_hpa, row),
            _partition_at(partition, row),
            T,
        )
        if diagnostic_outputs !== nothing
            statuses, psychrometric = diagnostic_outputs
            statuses[row] = status
            psychrometric[row] = psych
        end
        output_index = firstindex(wbgt_out) + row - 1
        @inbounds wbgt_out[output_index] = result.wbgt_c
        @inbounds wet_out[firstindex(wet_out) + row - 1] = result.natural_wet_bulb_c
        @inbounds globe_out[firstindex(globe_out) + row - 1] = result.globe_temperature_c
    end
    values = WBGTBatchResult{T}(wbgt_out, wet_out, globe_out)
    diagnostic_outputs === nothing && return values
    return _rcc_diagnostics(diagnostic_outputs..., values)
end

function _rcc_wbgt!(
    combination::_RCCWBGTCombination,
    wbgt_out::AbstractVector,
    wet_out::AbstractVector,
    globe_out::AbstractVector,
    air::AbstractVector,
    humidity::AbstractVector,
    wind::AbstractVector,
    time::AbstractVector,
    longitude,
    latitude;
    ghi_w_m2,
    pressure_hpa = DEFAULT_PRESSURE_HPA,
    partition::RadiationPartitionPolicy = LiljegrenClearnessFraction(),
    threaded::Bool = false,
    diagnostics::Bool = false,
)
    rows, T = _prepare_rcc_batch(
        air,
        humidity,
        wind,
        time,
        longitude,
        latitude,
        ghi_w_m2,
        pressure_hpa,
        partition,
        threaded,
    )
    _validate_batch_outputs(rows, T, wbgt_out, wet_out, globe_out)
    _validate_batch_aliases(
        (wbgt_out, wet_out, globe_out),
        air,
        humidity,
        wind,
        time,
        longitude,
        latitude,
        ghi_w_m2,
        pressure_hpa,
        _partition_values(partition),
    )
    return _execute_rcc_batch!(
        combination,
        rows,
        T,
        wbgt_out,
        wet_out,
        globe_out,
        air,
        humidity,
        wind,
        time,
        longitude,
        latitude,
        ghi_w_m2,
        pressure_hpa,
        partition,
        diagnostics,
    )
end

function _rcc_wbgt_batch(
    combination::_RCCWBGTCombination,
    air::AbstractVector,
    humidity::AbstractVector,
    wind::AbstractVector,
    time::AbstractVector,
    longitude,
    latitude;
    ghi_w_m2,
    pressure_hpa = DEFAULT_PRESSURE_HPA,
    partition::RadiationPartitionPolicy = LiljegrenClearnessFraction(),
    threaded::Bool = false,
    diagnostics::Bool = false,
)
    rows, T = _prepare_rcc_batch(
        air,
        humidity,
        wind,
        time,
        longitude,
        latitude,
        ghi_w_m2,
        pressure_hpa,
        partition,
        threaded,
    )
    wbgt = Vector{Union{Missing,T}}(undef, rows)
    wet = similar(wbgt)
    globe = similar(wbgt)
    return _execute_rcc_batch!(
        combination,
        rows,
        T,
        wbgt,
        wet,
        globe,
        air,
        humidity,
        wind,
        time,
        longitude,
        latitude,
        ghi_w_m2,
        pressure_hpa,
        partition,
        diagnostics,
    )
end

"""Return aligned RCCD167L WBGT and component temperatures."""
function rccd167l_wbgt_batch(air, humidity, wind, time, longitude, latitude; kwargs...)
    return _rcc_wbgt_batch(_RCCD167L, air, humidity, wind, time, longitude, latitude; kwargs...)
end

"""Write aligned RCCD167L WBGT and component temperatures."""
function rccd167l_wbgt!(wbgt_out, wet_out, globe_out, air, humidity, wind, time,
                        longitude, latitude; kwargs...)
    return _rcc_wbgt!(_RCCD167L, wbgt_out, wet_out, globe_out, air, humidity, wind,
                      time, longitude, latitude; kwargs...)
end

"""Return aligned RCCD207 WBGT and component temperatures."""
function rccd207_wbgt_batch(air, humidity, wind, time, longitude, latitude; kwargs...)
    return _rcc_wbgt_batch(_RCCD207, air, humidity, wind, time, longitude, latitude; kwargs...)
end

"""Write aligned RCCD207 WBGT and component temperatures."""
function rccd207_wbgt!(wbgt_out, wet_out, globe_out, air, humidity, wind, time,
                        longitude, latitude; kwargs...)
    return _rcc_wbgt!(_RCCD207, wbgt_out, wet_out, globe_out, air, humidity, wind,
                      time, longitude, latitude; kwargs...)
end

"""Return aligned RCC-NWS WBGT and component temperatures."""
function rcc_nws_wbgt_batch(air, humidity, wind, time, longitude, latitude; kwargs...)
    return _rcc_wbgt_batch(_RCCNWS, air, humidity, wind, time, longitude, latitude; kwargs...)
end

"""Write aligned RCC-NWS WBGT and component temperatures."""
function rcc_nws_wbgt!(wbgt_out, wet_out, globe_out, air, humidity, wind, time,
                        longitude, latitude; kwargs...)
    return _rcc_wbgt!(_RCCNWS, wbgt_out, wet_out, globe_out, air, humidity, wind,
                      time, longitude, latitude; kwargs...)
end
