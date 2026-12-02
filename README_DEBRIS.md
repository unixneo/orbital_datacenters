# Orbital Debris & Cascades

[Back to the main application README](README.md)

The `/debris` page recomputes the scenarios in Joseph R. Farah’s *Can low Earth orbit hold Starmind?*, v2.1, 28 November 2026. Farah’s §§2, 4–5 and 7 supply the grouped populations, central inputs and sensitivity cases. The exact shell volumes, Poisson first-hit model and break-even calculations are app extensions. [Farah’s derivation](https://drive.google.com/file/d/1H5H7UYUvWFmgTcLQhcKI7dFyGwNzO4oe/view)

## Reproduce the results

The scenario inputs and calculations live in [CascadeEstimate](app/services/cascade_estimate.rb). This command prints the inputs, both shell volumes in m³, scenario results, sensitivity rows, and thresholds without display rounding.

```sh
ruby -r ./app/services/cascade_estimate -r pp -e '
  scenarios = CascadeEstimate.scenarios
  pp scenarios
  pp CascadeEstimate.sensitivity(scenarios.last)
  pp scenarios.map { |scenario| CascadeEstimate.thresholds(scenario) }
'
```

The inner and outer radii use a spherical Earth radius of 6,371 km and the two altitude bounds. The exact volume is `(4π/3)(r_out³ − r_in³)`. The thin-shell approximation is `4πR²Δh` with the midpoint radius `R` and thickness `Δh`. Its omitted term is `πΔh³/3`. The calculator uses the exact volume, m² for effective cross-section, m/s for relative speed, and the Julian year of 31,557,600 s. It uses the source inputs at their available precision and rounds the results only in the view.

The upper-band duration evaluates the stated drag proxy as `1.2 × 2.75^((975 − 550)/100)` years before rounding. The source describes it as about 90 years. The factor and anchor are themselves approximate. The wider region uses Farah’s approximate population of 800,000 and specified durations of 100 years centrally and 300 years in the alternative. The 24-year sensitivity uses the stated scenario input. It comes from an inferred e-folding time for one historical fragment population rather than a measured lifetime for this modeled population.

## Exposure, probability, and break-even

- Along a fragment trajectory, `λ = ∫ n(t) A(t) v_rel(t) dt`. The units `m⁻³ × m² × m/s × s` cancel. For constant inputs, `λ = N_failed A v_rel τ / V`. It measures cumulative exposure and can exceed one.
- Farah uses `R₀ = Fλ`, where `F` is the number of breakup-capable fragments per event. A Poisson model gives `p = 1 − exp(−λ)`, the probability of at least one modeled hit for one fragment. Under fixed targets, catastrophic modeled hits, removal on first hit, and no double-counted targets, `Fp` is the expected count of secondary catastrophic collisions. The approximation `Fp ≈ Fλ` holds at low exposure.
- Given velocity and mass distributions, a catastrophic encounter rate can weight the local collision rate by the conditional probability of catastrophic breakup. When noncatastrophic hits can also remove fragments, the catastrophic first-impact probability is the integral of the catastrophic hazard times survival against all absorbing impact hazards.
- Holding all other inputs fixed, each critical target count, duration or area equals its central value multiplied by `λ_critical / λ_central`. The critical exposures are `1/F` and `−ln(1 − 1/F)` for the linear and first-hit calculations, respectively. The latter has a finite solution only when `F > 1`. Fractional satellite thresholds are continuous model outputs. The sensitivity cases vary selected assumptions and supply no probability distribution for them.

## Interpretation and sources

The homogeneous model assumes a fixed derelict population, uniform mixing, and effective fixed inputs for area, speed, duration and fragment yield. Actual encounter rates also depend on overlap in orbital planes, relative-velocity distributions, and residence time in each band. Drag varies with atmospheric density, perigee and fragment area-to-mass ratio. Replacement can accumulate derelicts while successful disposal or removal clears them. Target depletion and repeated strikes can reduce distinct secondary breakups. These effects can move the estimate in either direction.

A multi-type branching model would use a matrix of expected secondary breakups by orbital family, with off-diagonal entries representing coupling. The spectral radius of the reachable population of types determines the threshold for early growth under fixed conditions. This requires data beyond the scalar scenarios. Lewis and Kessler compare catalog populations with thresholds in a model of fragment production and decay. Farah’s companion simulator adds assumptions about avoidance, disposal, drag and untracked debris. The app does not reproduce or validate those models. [Lewis and Kessler (2025)](https://conference.sdo.esoc.esa.int/proceedings/sdc9/paper/305/SDC9-paper305.pdf) · [Farah’s simulator](https://github.com/jrfarah/orbital_physics_sim)

The total cap, nominal operational bands, milestone dates and debris plan condition come from FCC order DA 26-1273 (grant page 2, grant conditions 4 and 10, and order ¶11). The grouped ceilings are taken from Farah’s reproduction of the May 29 SpaceX filing. A full deployment cannot reach every group ceiling simultaneously. [Copy of the FCC order](https://eu-assets.contentstack.com/v3/assets/blt23eb5bbc4124baa6/bltf4cdf2af47159e12/6b071c5f5506bb38bca5b0ec/FCC_report_and_order_on_SpaceX_Starmind_AI_constellation_11-25-2026.pdf) · [SpaceX filing](https://api-prod.fcc.gov/icfs-attachment/exp/api/v1/52755717cf894b1068ecb8a42f851ce9)

[Back to the main application README](README.md)
