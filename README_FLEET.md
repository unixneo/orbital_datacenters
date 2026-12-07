# Fleet Design & Tradeoffs

[Back to the main application README](README.md)

**Work in progress.** The `/fleet-design` page uses worked examples to show what changes across a pair of designs. Select a scenario and expand **View assumptions** for the inputs and limitations. Use the power and cooling comparisons for preliminary sizing and the debris comparisons to explore sensitivity to assumptions.

**Compare this scenario in Fleet Design** carries the calculator’s IT load as the fleet target along with its power and cooling assumptions. Each worked orbit supplies its own period and sunlight fraction. The comparison shows the fleet target, the installed fleet capacity after rounding to whole spacecraft, and each spacecraft’s IT capacity. **Open Power & Heat** loads that spacecraft’s power and cooling inputs, including its derived orbit.

**Compare derelict residence** uses the selected case’s active spacecraft count in Farah’s 946–1,002 km reference shell. It applies the worked replacement interval, disposal failure probability, and two residence times shown in the table. The 600 km power orbit supplies the lighting assumptions. The **Farah reference** tab shows the published upper-band inputs alongside the app’s smaller-population case.

| Comparison | What it shows | What limits the result |
| --- | --- | --- |
| Spacecraft size | The same IT load can be spread across many small spacecraft or concentrated on fewer large ones. Fleet area scales with installed capacity under the shared settings. | The model has no fixed overhead per spacecraft. Packaging, spare capacity, and deployment limits could change the relative sizing. |
| Eclipse conditions | Changing the Sun angle changes eclipse duration and the associated battery and recharge requirements at the same altitude. | The example describes one orbit at each angle. Seasonal lighting, battery aging, and contingency reserve are outside the calculation. |
| Farah reference | Both pages use the same upper-band reference. The comparison changes the population while preserving the failed fraction and encounter assumptions. | Matching the published inputs checks consistency between pages. Actual geometry, collision cross-section, and fragment residence could shift the result, especially around `R₀ = 1`. |
| Derelict residence | At steady state, a constant disposal failure rate multiplied by mean derelict residence gives the expected failed-target count. Fragment exposure stays fixed to isolate this effect. | The two residence times are illustrative. Actual drag, removal, and changes in fleet size can affect how derelicts accumulate. |

The scenario definitions live in [FleetDesign::Scenarios](app/services/fleet_design/scenarios.rb) and call the existing power and debris calculators.

The orbit period is `2π√(r³/μ)`. A cylindrical Earth shadow gives an eclipse fraction of `acos(√(1 − (R/r)²) / cos β) / π` for `|β| < asin(R/r)`, and zero at higher angles. Here `β` is the Sun angle above the orbital plane, `r` the orbital radius, and `R` the spherical Earth radius. The derived orbit period and sunlight fraction feed the power calculator. [JPL Earth gravity parameter](https://ssd.jpl.nasa.gov/astro_par.html) · [NASA eclipse geometry](https://gpm.nasa.gov/sites/default/files/document_files/GPMGeolocationToolkitATBDv2.1-2012-07-31.pdf#page=42)

See [README_DEBRIS.md](README_DEBRIS.md) for the cascade equations and reference scenarios.
