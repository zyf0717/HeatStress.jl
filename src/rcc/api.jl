function _rcc_wbgt(
    combination::_RCCWBGTCombination,
    air_temperature_c::Union{Missing,Real},
    relative_humidity_percent::Union{Missing,Real},
    wind_speed_m_s::Union{Missing,Real},
    time::Union{Missing,DateTime,ZonedDateTime},
    longitude_deg::Union{Missing,Real},
    latitude_deg::Union{Missing,Real};
    ghi_w_m2,
    pressure_hpa = DEFAULT_PRESSURE_HPA,
    partition::RadiationPartitionPolicy = LiljegrenClearnessFraction(),
    diagnostics::Bool = false,
)
    ghi_w_m2 isa Union{Missing,Real} || throw(ArgumentError(
        "ghi_w_m2 must be a Real value or missing",
    ))
    pressure_hpa isa Union{Missing,Real} || throw(ArgumentError(
        "pressure_hpa must be a Real value or missing",
    ))
    partition = _rcc_validate_scalar_partition(partition)
    T = _rcc_scalar_float_type(
        air_temperature_c,
        relative_humidity_percent,
        wind_speed_m_s,
        longitude_deg,
        latitude_deg,
        ghi_w_m2,
        pressure_hpa,
        partition,
    )
    status, psych, values = _rcc_row_from_time(
        combination,
        air_temperature_c,
        relative_humidity_percent,
        wind_speed_m_s,
        time,
        longitude_deg,
        latitude_deg,
        ghi_w_m2,
        pressure_hpa,
        partition,
        T,
    )
    diagnostics || return values
    return _rcc_diagnostics(status, psych, values)
end

function _rcc_diagnostics(status, psych, values)
    return (; status, psychrometric_wet_bulb_c = psych,
            natural_wet_bulb_c = values.natural_wet_bulb_c,
            globe_temperature_c = values.globe_temperature_c, wbgt_c = values.wbgt_c)
end

"""
    rccd167l_wbgt(air_temperature_c, relative_humidity_percent,
                  wind_speed_m_s, time, longitude_deg, latitude_deg;
                  ghi_w_m2, pressure_hpa=1010.0,
                  partition=LiljegrenClearnessFraction(), diagnostics=false)

Estimate WBGT using the RCC WP-25-001 Dim167L globe and RCCNL natural
wet-bulb components. GHI is required and wind is consumed without height
conversion.
"""
function rccd167l_wbgt(air, humidity, wind, time, longitude, latitude; kwargs...)
    return _rcc_wbgt(_RCCD167L, air, humidity, wind, time, longitude, latitude; kwargs...)
end

"""
    rcc_nws_wbgt(air_temperature_c, relative_humidity_percent,
                 wind_speed_m_s, time, longitude_deg, latitude_deg;
                 ghi_w_m2, pressure_hpa=1010.0,
                 partition=LiljegrenClearnessFraction(), diagnostics=false)

Estimate the RCC WP-25-001 Table 5 NWS combination: Dim228 globe plus RCC-NWS
natural wet bulb. This does not reproduce the operational NDFD preprocessing
chain.
"""
function rcc_nws_wbgt(air, humidity, wind, time, longitude, latitude; kwargs...)
    return _rcc_wbgt(_RCCNWS, air, humidity, wind, time, longitude, latitude; kwargs...)
end

"""
    rccd207_wbgt(air_temperature_c, relative_humidity_percent,
                  wind_speed_m_s, time, longitude_deg, latitude_deg;
                  ghi_w_m2, pressure_hpa=1010.0,
                  partition=LiljegrenClearnessFraction(), diagnostics=false)

Estimate WBGT using the RCC WP-25-001 Dim207 globe and RCCNL natural
wet-bulb components. GHI is required and wind is consumed without height
conversion.
"""
function rccd207_wbgt(air, humidity, wind, time, longitude, latitude; kwargs...)
    return _rcc_wbgt(_RCCD207, air, humidity, wind, time, longitude, latitude; kwargs...)
end
