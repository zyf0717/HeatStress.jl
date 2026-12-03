using CSV
using Dates
using TimeZones
using Test

@testset "RCC component and scalar models" begin
    rows = collect(CSV.File(_RCC_FIXTURE))
    for row in rows
        common = (
            row.air_temperature_c,
            row.relative_humidity_percent,
            row.wind_speed_m_s,
            row.ghi_w_m2,
        )
        nws_wet = rcc_nws_natural_wet_bulb_temperature(
            common...;
            pressure_hpa = row.pressure_hpa,
        )
        nonlinear_wet = rccnl_natural_wet_bulb_temperature(
            common...;
            pressure_hpa = row.pressure_hpa,
        )
        dim228 = dim228_globe_temperature(
            common...,
            row.solar_zenith_deg,
            row.direct_fraction,
        )
        dim167 = dim167l_globe_temperature(
            common...,
            row.solar_zenith_deg,
            row.direct_fraction,
        )
        @test nws_wet ≈ row.rcc_nws_natural_wet_bulb_c atol = row.atol_c rtol = row.rtol
        @test nonlinear_wet ≈ row.rccnl_natural_wet_bulb_c atol = row.atol_c rtol = row.rtol
        @test dim228 ≈ row.dim228_globe_c atol = row.atol_c rtol = row.rtol
        @test dim167 ≈ row.dim167l_globe_c atol = row.atol_c rtol = row.rtol

        args = (common[1:3]..., DateTime(row.time), row.longitude_deg, row.latitude_deg)
        weather = (; ghi_w_m2 = row.ghi_w_m2, pressure_hpa = row.pressure_hpa)
        for (model, expected) in ((rccd167l_wbgt, row.default_167l_wbgt_c),
                                  (rccd207_wbgt, row.default_207_wbgt_c),
                                  (rcc_nws_wbgt, row.default_nws_wbgt_c))
            diagnostic = model(args...; weather..., diagnostics = true)
            @test diagnostic.status == :ok
            @test diagnostic.psychrometric_wet_bulb_c ≈ row.psychrometric_wet_bulb_c atol=row.atol_c
            @test diagnostic.wbgt_c ≈ expected atol=row.atol_c
        end
        dim207 = dim207_globe_temperature(common..., row.solar_zenith_deg, row.direct_fraction)
        @test dim207 ≈ row.dim207_globe_c atol=row.atol_c
        fixed207 = rccd207_wbgt(args...; weather..., partition = FixedDirectFraction(row.direct_fraction))
        @test fixed207.wbgt_c ≈ row.rccd207_wbgt_c atol=row.atol_c

        policy = FixedDirectFraction(row.direct_fraction)
        nws = rcc_nws_wbgt(
            common[1:3]...,
            DateTime(row.time),
            row.longitude_deg,
            row.latitude_deg;
            ghi_w_m2 = row.ghi_w_m2,
            pressure_hpa = row.pressure_hpa,
            partition = policy,
        )
        rccd = rccd167l_wbgt(
            common[1:3]...,
            DateTime(row.time),
            row.longitude_deg,
            row.latitude_deg;
            ghi_w_m2 = row.ghi_w_m2,
            pressure_hpa = row.pressure_hpa,
            partition = policy,
        )
        @test nws.natural_wet_bulb_c ≈ row.rcc_nws_natural_wet_bulb_c atol = row.atol_c rtol = row.rtol
        @test nws.globe_temperature_c ≈ row.dim228_globe_c atol = row.atol_c rtol = row.rtol
        @test nws.wbgt_c ≈ row.rcc_nws_wbgt_c atol = row.atol_c rtol = row.rtol
        @test rccd.natural_wet_bulb_c ≈ row.rccnl_natural_wet_bulb_c atol = row.atol_c rtol = row.rtol
        @test rccd.globe_temperature_c ≈ row.dim167l_globe_c atol = row.atol_c rtol = row.rtol
        @test rccd.wbgt_c ≈ row.rccd167l_wbgt_c atol = row.atol_c rtol = row.rtol
    end

    # The source-defined 1 m/s Dimiceli floor applies before the wind exponent.
    globe_zero = dim167l_globe_temperature(30.0, 50.0, 0.0, 700.0, 30.0, 0.7)
    globe_floor = dim167l_globe_temperature(30.0, 50.0, 1.0, 700.0, 30.0, 0.7)
    @test globe_zero == globe_floor
    @test dim228_globe_temperature(30.0, 50.0, 0.0, 700.0, 30.0, 0.7) ==
          dim228_globe_temperature(30.0, 50.0, 1.0, 700.0, 30.0, 0.7)

    # At exactly 87 degrees the night coefficient owns the threshold.
    night_boundary = dim167l_globe_temperature(30.0, 50.0, 2.0, 0.0, 87.0, 0.7)
    night_later = dim167l_globe_temperature(30.0, 50.0, 2.0, 0.0, 100.0, 0.7)
    day_before = dim167l_globe_temperature(30.0, 50.0, 2.0, 0.0, prevfloat(87.0), 0.7)
    @test night_boundary == night_later
    @test day_before != night_boundary

    @test_throws ArgumentError rccnl_natural_wet_bulb_temperature(30.0, 50.0, 0.0, 500.0)
    @test isfinite(rcc_nws_natural_wet_bulb_temperature(30.0, 50.0, 0.0, 500.0))
    @test_throws ArgumentError rccnl_natural_wet_bulb_temperature(30.0, 50.0, -0.1, 500.0)
    @test_throws ArgumentError dim167l_globe_temperature(30.0, 50.0, 2.0, -1.0, 30.0, 0.7)
    @test ismissing(dim228_globe_temperature(30.0, 50.0, 2.0, 10.0, 90.0, 0.7))

    @test ismissing(rccnl_natural_wet_bulb_temperature(missing, 50.0, 1.0, 500.0))
    @test ismissing(dim167l_globe_temperature(30.0, missing, 1.0, 500.0, 30.0, 0.7))
    for (time, pressure, rh) in ((missing, 1010., 50.), (DateTime(2025), missing, 50.),
                                 (DateTime(2025), 1010., 0.))
        result = rccd167l_wbgt(30., rh, 1., time, 0., 0.; ghi_w_m2=500.,
                              pressure_hpa=pressure, diagnostics=true)
        @test result.status == :invalid_input
        @test all(ismissing, values(result)[2:end])
    end

    result32 = rccd167l_wbgt(
        30f0, 50f0, 1f0, DateTime(2025, 7, 1, 12), 0f0, 0f0;
        ghi_w_m2 = 500f0,
        pressure_hpa = 900f0,
        partition = FixedDirectFraction(0.7f0),
    )
    @test result32 isa WBGTResult{Float32}
    @test all(value -> value isa Float32, (
        result32.wbgt_c,
        result32.natural_wet_bulb_c,
        result32.globe_temperature_c,
    ))

    @test all(isfinite, rccnl_natural_wet_bulb_temperature.(
        [25.0, 30.0], [50.0, 60.0], [1.0, 2.0], [400.0, 600.0],
    ))
    @test all(isfinite, dim167l_globe_temperature.(
        [25.0, 30.0], [50.0, 60.0], [1.0, 2.0], [400.0, 600.0],
        [30.0, 40.0], [0.6, 0.7],
    ))

    default_partition = rccd167l_wbgt(
        30.0, 50.0, 2.0, DateTime(2025, 7, 1, 12), 0.0, 0.0;
        ghi_w_m2 = 700.0,
    )
    @test isfinite(default_partition.wbgt_c)

    default_zero_radiation = rccd167l_wbgt(
        27.0, 75.0, 1.5, DateTime(2025, 7, 1), 0.0, 0.0;
        ghi_w_m2 = 0.0,
    )
    @test isfinite(default_zero_radiation.wbgt_c)
end

@testset "RCC station domain" begin
    day = DateTime(2025, 3, 20, 12)
    night = DateTime(2025, 3, 20)
    estimate(time; ghi=0.0, air=29., humidity=65., wind=2., lon=0., lat=0., pressure=1010.) =
        rccd207_wbgt(air, humidity, wind, time, lon, lat; ghi_w_m2=ghi, pressure_hpa=pressure,
                     diagnostics=true)
    @test estimate(night; ghi=prevfloat(0.5)) == estimate(night)
    @test estimate(day; ghi=prevfloat(0.5)) == estimate(day)
    @test estimate(day; ghi=0.5).natural_wet_bulb_c > estimate(day).natural_wet_bulb_c
    @test estimate(day; humidity=100., air=32.123).psychrometric_wet_bulb_c === 32.123
    @test estimate(ZonedDateTime(2025, 3, 20, 20, tz"Asia/Singapore"); ghi=600.) ==
        estimate(day; ghi=600.)
    @test estimate(DateTime(1800)).status == :ok
    @test estimate(DateTime(2200) - Millisecond(1)).status == :ok
    @test estimate(DateTime(1800) - Millisecond(1)).status == :invalid_input
    @test estimate(DateTime(2200)).status == :invalid_input
    @test estimate(night; ghi=0.5, humidity=0.).status == :invalid_input
    @test estimate(day; lon=181.).status == :invalid_input
    @test estimate(day; lat=missing).status == :invalid_input
    @test estimate(day; lat=NaN).status == :invalid_input
    @test estimate(day; pressure=0.).status == :invalid_input
    @test estimate(day; air=-237.3).status == :invalid_input
    @test estimate(day; air=-237., humidity=0.01).status == :numeric_error
    @test estimate(day; ghi=1e300).status == :numeric_error
    for twilight in (night, DateTime(2025, 3, 20, 6, 19, 27))
        result = estimate(twilight; ghi=0.5)
        @test result.status == :outside_model_domain
        @test all(ismissing, values(result)[2:end])
    end
    utc = DateTime(2025, 3, 20, 9)
    bright = (32., 55., 2., utc, 0., 0.)
    @test rccd207_wbgt(bright...; ghi_w_m2=1000., partition=LiljegrenClearnessFraction()) ==
          rccd207_wbgt(bright...; ghi_w_m2=1000., partition=FixedDirectFraction(0.9))
    for zenith in (prevfloat(87.), 87., nextfloat(87.))
        globe(ghi) = dim207_globe_temperature(29., 65., 2., ghi, zenith, 0.6)
        @test globe(prevfloat(0.5)) == globe(0.)
        @test ismissing(globe(0.5)) == (zenith >= 87.)
    end
end
