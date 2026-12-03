# RCC kernel alignment tasks

## Status

- [ ] Planned
- [ ] In progress
- [x] Complete

## Tasks

- [x] Implement station preparation and three model combinations.
- [x] Update fixtures, regression tests, source registry and user documentation.
- [x] Verify focused and full suites and cross-check against compiled C.

## Validation evidence

- Julia 1.10.11 passed 343 focused RCC assertions and the full package test
  suite with `HEATSTRESS_QUALITY=1` (Aqua and JET).
- A C11 shared library built locally with `cc -O2` from rccwbgt commit
  `9b53199d535b5e3ff6996a5c405f86f255961b33` matched Julia's scalar,
  allocating and preallocated diagnostics on 10,629 observations for each of
  three models. All statuses agreed. The largest absolute difference across
  the four successful Float64 temperatures was 9.95 × 10⁻¹⁴ °C.
- The independent 256-bit fixture generator reproduced the committed CSV
  byte-for-byte. The documentation build passed exported-symbol checks.

Reproduce the cross-check by compiling the reference shared library and
running `julia --project=. validation/compare_rcc_kernel.jl /path/to/librccwbgt.so`.
