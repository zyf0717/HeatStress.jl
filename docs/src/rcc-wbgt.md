# RCC estimated WBGT

HeatStress provides three estimators from RCC WP-25-001:

- `rccd167l_wbgt`: Dim167L globe temperature plus RCCNL natural wet bulb.
- `rccd207_wbgt`: Dim207 globe temperature plus RCCNL natural wet bulb.
- `rcc_nws_wbgt`: the report's evaluated Dim228 globe plus RCC-NWS natural
  wet-bulb combination.

All three return `WBGTResult`; their aligned batches return `WBGTBatchResult`. They
are estimated-WBGT models from meteorological inputs, unlike
`wbgt_with_solar_load` and `wbgt_without_solar_load`, which combine measured or
otherwise supplied component temperatures.

```julia
using Dates, HeatStress

result = rccd167l_wbgt(
    32.0, 40.0, 2.0, DateTime(2025, 7, 1, 12), 0.0, 0.0;
    ghi_w_m2 = 800.0,
    pressure_hpa = 900.0,
)
```

Supply air temperature above −237.3 °C, relative humidity in (0, 100] percent,
positive station pressure in hPa, model-ready wind in m/s, and nonnegative
measured or modelled GHI in W/m². RCCNL requires positive wind. RCC-NWS
accepts zero wind. All three globe equations apply a 1 m/s wind floor.

With the default `partition=LiljegrenClearnessFraction()`, the RCC estimators use USNO geometric
solar coordinates and Earth–Sun distance for UTC years 1800 through 2199.
Julia timestamps have millisecond resolution. Float64 station inputs match the
precision of the C ABI. Float32 results are rounded after the calculation.
The clearness ratio used in the direct-beam calculation is capped at 0.85
and the direct fraction at 0.9. Direct beam is zero at zenith ≥89.5°.
`FixedDirectFraction(value)` overrides the RCC partition.

RCC calculations treat GHI below 0.5 W/m² as zero. A reading of exactly
0.5 W/m² counts as radiation. At zenith ≥87° with positive effective GHI
the station observation is outside the model domain. At zero effective GHI
the normal day or night globe coefficient applies.

Pass `diagnostics=true` to an RCC scalar or batch estimator to obtain a named tuple
with `status`, `psychrometric_wet_bulb_c`, `natural_wet_bulb_c`,
`globe_temperature_c` and `wbgt_c`. The status is `:ok`, `:invalid_input`,
`:outside_model_domain` or `:numeric_error`. All returned temperatures are
`missing` for a failed or incomplete station observation. The ordinary scalar
and batch results use the same row decisions. Batches continue past failed
observations. Diagnostic batches return a vector for each field. The `!` form
uses the three supplied output vectors and allocates the status and psychrometric
vectors when diagnostics are requested. Malformed calls, including incompatible array lengths, raise exceptions.

## Component functions

```julia
psychrometric_wet_bulb_nws(air_c, rh_percent; pressure_hpa=1010.0)
rcc_nws_natural_wet_bulb_temperature(air_c, rh_percent, wind_m_s, ghi_w_m2;
                                      pressure_hpa=1010.0)
rccnl_natural_wet_bulb_temperature(air_c, rh_percent, wind_m_s, ghi_w_m2;
                                    pressure_hpa=1010.0)
dim207_globe_temperature(air_c, rh_percent, wind_m_s, ghi_w_m2,
                         solar_zenith_deg, direct_fraction)
dim228_globe_temperature(air_c, rh_percent, wind_m_s, ghi_w_m2,
                         solar_zenith_deg, direct_fraction)
dim167l_globe_temperature(air_c, rh_percent, wind_m_s, ghi_w_m2,
                          solar_zenith_deg, direct_fraction)
```

These scalar components broadcast normally. The globe component boundary uses
geometric zenith in degrees and direct-horizontal/GHI fraction explicitly;
composed APIs calculate geometry and the selected partition.

## Aligned batches

```julia
batch = rccd167l_wbgt_batch(
    air, relative_humidity, wind, times, longitude, latitude;
    ghi_w_m2 = ghi,
    pressure_hpa = pressure,
)

rccd167l_wbgt!(wbgt_out, wet_out, globe_out,
    air, relative_humidity, wind, times, longitude, latitude;
    ghi_w_m2 = ghi,
    pressure_hpa = pressure,
)
```

Coordinates, GHI, pressure, and a fixed fraction may be shared scalars or
aligned vectors. Shapes, output storage, partition arguments and aliasing are checked before
preallocated writes. RCC batches execute serially.

## NWS scope boundary

`rcc_nws_wbgt` names the component combination documented and evaluated in
RCC WP-25-001 Table 5. It is not a bit-for-bit implementation of the current
NWS/NDFD forecast production chain. In particular, it excludes NDFD cloud-cover
solar estimation, land-cover wind downscaling,
pressure reduction, gridded albedo, and forecast-grid processing.

Source fidelity and independent equation fixtures do not establish universal
observational accuracy. No estimator is presented as universally correct;
model selection remains an application decision.

```@docs
HeatStress.psychrometric_wet_bulb_nws
HeatStress.rcc_nws_natural_wet_bulb_temperature
HeatStress.rccnl_natural_wet_bulb_temperature
HeatStress.dim207_globe_temperature
HeatStress.dim228_globe_temperature
HeatStress.dim167l_globe_temperature
HeatStress.rccd207_wbgt
HeatStress.rccd207_wbgt_batch
HeatStress.rccd207_wbgt!
HeatStress.rccd167l_wbgt
HeatStress.rcc_nws_wbgt
HeatStress.rccd167l_wbgt_batch
HeatStress.rccd167l_wbgt!
HeatStress.rcc_nws_wbgt_batch
HeatStress.rcc_nws_wbgt!
```
