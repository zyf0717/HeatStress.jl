# USNO approximate solar coordinates. UTC days since J2000.0 determine both
# the apparent solar time and the Earth–Sun distance used by the RCC partition.
function _rcc_sun(utc::DateTime, longitude::Real, latitude::Real)
    seconds = Dates.datetime2unix(utc)
    days = (seconds - 946728000) / 86400
    anomaly = deg2rad(357.529 + 0.98560028 * days)
    mean_longitude = deg2rad(280.459 + 0.98564736 * days)
    longitude_sun = mean_longitude + deg2rad(1.915 * sin(anomaly) + 0.020 * sin(2anomaly))
    obliquity = deg2rad(23.439 - 0.00000036 * days)
    right_ascension = atan(cos(obliquity) * sin(longitude_sun), cos(longitude_sun))
    declination = asin(sin(obliquity) * sin(longitude_sun))
    equation_of_time = rem(mean_longitude - right_ascension, 2π, RoundNearest)
    utc_day = seconds / 86400
    hour_angle = deg2rad(360 * (utc_day - floor(utc_day) - 0.5) + Float64(longitude)) +
        equation_of_time
    lat = deg2rad(Float64(latitude))
    cosine = sin(lat) * sin(declination) + cos(lat) * cos(declination) * cos(hour_angle)
    distance_au = 1.00014 - 0.01671 * cos(anomaly) - 0.00014 * cos(2anomaly)
    return clamp(cosine, -1.0, 1.0), distance_au
end

function _rcc_partition(::LiljegrenClearnessFraction, ghi::T, cosine, distance_au) where {T}
    (iszero(ghi) || cosine <= cos(deg2rad(89.5))) && return zero(T)
    toa = LILJEGREN_SOLAR_CONSTANT_W_M2 * cosine / distance_au^2
    clearness = min(ghi / toa, T(0.85))
    return min(exp(3 - T(1.34) * clearness - T(1.65) / clearness), T(0.9))
end

function _rcc_partition(policy::FixedDirectFraction, ghi::T, cosine, distance_au) where {T}
    return T(_rcc_validate_direct_fraction(policy.value))
end
