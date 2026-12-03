@enum _RCCWBGTCombination _RCCD167L _RCCD207 _RCCNWS

@inline _rcc_partition_value_type(::LiljegrenClearnessFraction) = Union{}
@inline _rcc_partition_value_type(policy::FixedDirectFraction{<:Real}) =
    typeof(float(policy.value))

function _rcc_validate_scalar_partition(policy)
    policy isa LiljegrenClearnessFraction && return policy
    policy isa FixedDirectFraction{<:Real} && return policy
    throw(ArgumentError(
        "scalar partition must be LiljegrenClearnessFraction() or a fixed Real fraction",
    ))
end

function _rcc_scalar_float_type(
    air,
    humidity,
    wind,
    longitude,
    latitude,
    ghi,
    pressure,
    partition::RadiationPartitionPolicy,
)
    T = _common_float_type(air, humidity, wind, longitude, latitude, ghi, pressure)
    partition_type = _rcc_partition_value_type(partition)
    return partition_type === Union{} ? T : promote_type(T, partition_type)
end

function _rcc_row_from_time(
    combination::_RCCWBGTCombination,
    air_temperature_c::Union{Missing,Real},
    relative_humidity_percent::Union{Missing,Real},
    wind_speed_m_s::Union{Missing,Real},
    time::Union{Missing,DateTime,ZonedDateTime},
    longitude_deg::Union{Missing,Real},
    latitude_deg::Union{Missing,Real},
    ghi_w_m2::Union{Missing,Real},
    pressure_hpa::Union{Missing,Real},
    partition::RadiationPartitionPolicy,
    ::Type{T},
) where {T<:AbstractFloat}
    empty_result = WBGTResult{T}(missing, missing, missing)
    if ismissing(time) || ismissing(longitude_deg) || ismissing(latitude_deg) ||
            any(ismissing, (air_temperature_c, relative_humidity_percent, wind_speed_m_s,
                           ghi_w_m2, pressure_hpa))
        return (:invalid_input, missing, empty_result)
    end

    # Compare thresholds and evaluate the station equations in at least C double precision.
    F = promote_type(T, Float64)
    air, humidity, wind, ghi, pressure = F.((air_temperature_c, relative_humidity_percent,
                                            wind_speed_m_s, ghi_w_m2, pressure_hpa))
    utc = _utc_datetime(time)
    valid = 1800 <= year(utc) < 2200 && -180 <= longitude_deg <= 180 && -90 <= latitude_deg <= 90 &&
        isfinite(air) && air > F(-237.3) && 0 < humidity <= 100 &&
        isfinite(pressure) && pressure > 0 && isfinite(ghi) && ghi >= 0 &&
        isfinite(wind) && (combination == _RCCNWS ? wind >= 0 : wind > 0)
    valid || return (:invalid_input, missing, empty_result)

    ghi = _rcc_effective_ghi(ghi)
    cosine, distance_au = _rcc_sun(utc, longitude_deg, latitude_deg)
    daytime = cosine > cos(deg2rad(RCC_DIMICELI_DAY_ZENITH_DEG))
    !daytime && ghi > 0 && return (:outside_model_domain, missing, empty_result)

    psych = _rcc_psychrometric_solve(air, humidity, pressure)
    ismissing(psych) && return (:numeric_error, missing, empty_result)
    wet = combination == _RCCNWS ? _rcc_nws_wet(air, psych, wind, ghi) :
                                  _rccnl_wet(air, psych, wind, ghi)
    fraction = _rcc_partition(partition, ghi, cosine, distance_au)
    coefficient = if combination == _RCCD167L
        RCC_DIM167L_DAY_COEFFICIENT
    elseif combination == _RCCD207
        RCC_DIM207_DAY_COEFFICIENT
    else
        RCC_DIM228_DAY_COEFFICIENT
    end
    globe = _rcc_globe_from_sun(air, humidity, wind, ghi, F(cosine), daytime,
                                fraction, F(coefficient), combination == _RCCD167L)
    ismissing(globe) && return (:numeric_error, missing, empty_result)
    wbgt = F(0.1) * air + F(0.2) * globe + F(0.7) * wet
    wbgt_out, wet_out, globe_out, psych_out = T.((wbgt, wet, globe, psych))
    all(isfinite, (wbgt_out, wet_out, globe_out, psych_out)) ||
        return (:numeric_error, missing, empty_result)
    return (:ok, psych_out, WBGTResult{T}(wbgt_out, wet_out, globe_out))
end
