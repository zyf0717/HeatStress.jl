# RCC kernel alignment

The default station calculation follows the rccwbgt v1 C kernel at
`9b53199` for RCCD167L, RCCD207 and RCC-NWS. This supersedes the RCC solar,
humidity, failure and partial-result contracts in 021. Liljegren retains the
partition and geometry specified for that model.

- Compute geometric solar zenith and Earth–Sun distance from USNO approximate
  solar coordinates over UTC years 1800 through 2199.
- Validate each observation before applying the 0.5 W/m² irradiance threshold.
  Use zero below the threshold in every component. Cap the clearness ratio at
  0.85 for the partition only, bound direct fraction at 0.9, and use zero beam
  at or beyond 89.5°. A fixed fraction remains a caller override.
- At zenith ≥87° with positive effective irradiance the entire observation is
  outside the model domain. Zero effective irradiance uses the ordinary globe
  calculation at the solar angle of the observation.
- Require air above −237.3 °C, RH in (0,100], positive station pressure, valid
  coordinates, finite nonnegative irradiance and model-ready wind. RCCNL
  requires positive wind. RCC-NWS accepts calm wind. Return air temperature
  directly as psychrometric wet bulb at saturation. Otherwise perform the five
  Appendix B updates and reject a dew point at or below −237.3 °C.
- Add Dim207 (equation 3 with daytime coefficient 0.207) paired with RCCNL.
  All three models have scalar, allocating and preallocated batch interfaces.
- Keep Julia value result types. A failed or incomplete observation yields
  missing temperatures and execution continues with the next batch row.
  Call-level shape, policy and output-storage errors remain exceptions.
  Scalar and batch diagnostics expose the row status and all four temperatures.
- Validate component equations with independent high-precision fixtures and
  compare default timestamp-driven results and row decisions against the pinned
  compiled C kernel. Include twilight thresholds, saturation, calm wind, invalid
  rows, UTC boundaries and all three model combinations.

## Authorities

- [WP-25-001, equations 1, 3–4, 8–9, Table 5 and Appendix B](https://econet.climate.ncsu.edu/wp-content/uploads/2025/07/WP-25-001_FINAL.pdf)
- [WP-23-001, Appendix A, low-irradiance processing](https://www.trmc.osd.mil/wiki/download/attachments/240255069/WP-23-001.pdf#page=37)
- [USNO approximate solar coordinates](https://aa.usno.navy.mil/faq/sun_approx)
- [C compatibility reference for the partition caps, twilight safeguard and row semantics](https://github.com/zyf0717/rccwbgt/blob/9b53199d535b5e3ff6996a5c405f86f255961b33/src/rccwbgt.c)
