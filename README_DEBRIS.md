# Orbital debris and cascade estimate

[Back to the main application README](README.md)

The `/debris` page examines the cascade calculation in Joseph R. Farah’s companion PDF, *Can low Earth orbit hold Starmind? A back-of-the-envelope Kessler estimate for SpaceX’s filed constellation*, version 2.1, dated 28 November 2026. It is inspired by [Astraveo’s video](https://www.youtube.com/watch?v=piuEOeBkNQc). The page treats the calculation as a transparent Fermi estimate, not as a forecast or a full orbital simulation.

## Model

The PDF estimates a collision reproduction number:

```text
R₀ = F × n × A × d
```

- `F`: fragments from one catastrophic collision that are themselves large enough to catastrophically break up a similar target.
- `n`: density of collision targets, here failed satellites only.
- `A`: average projected target cross-section.
- `d = v × τ`: distance a fragment travels at relative speed `v` over its assumed lifetime `τ`.

The PDF uses `nAd` as the cumulative collision exposure per fragment and scales it linearly by `F`. The app also shows a first-hit calculation. Under a constant-rate Poisson model the chance of at least one catastrophic hit is `1 − exp(−nAd)`. If a fragment is consumed on impact, it can directly cause at most one such hit, so the first-hit reproduction number is `F × (1 − exp(−nAd))`. This assumes a fixed target population and omits competition among fragments for the same target. In the simplified branching model, `R₀ > 1` means each generation can produce more collisions than the preceding one.

The shell volume approximation is `V ≈ 4πR²Δh`, where `R` is the mean orbital radius and `Δh` the shell thickness. Target density is failed satellites divided by that volume. For the modeled 56–500 km thicknesses and roughly 7,200 km radii, using the exact difference between outer and inner sphere volumes barely changes the result. The app implements these calculations in `CascadeEstimate` using SI-to-kilometer area conversion and the PDF’s rounded seconds per year.

## Displayed scenarios

| Case | Population | Failed fraction | Volume | Fragment lifetime | PDF linear R₀ | First-hit R₀ |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Dense upper band, 946–1,002 km | 503,630 | 1% | 37.96 billion km³ | 90 years | about 150 | about 78 |
| Fragments spread across 600–1,100 km | 800,000 | 1% | 327.62 billion km³ | 100 years | about 31 | about 26.5 |

Both use `F = 100`, `A = 400 m²` (`4 × 10⁻⁴ km²`), and `v = 10 km/s`. The PDF’s upper-band lifetime is the approximately 90-year value from its alternative drag scaling; its broad-region case uses 100 years. These are deliberately conservative lifetime anchors compared with the longer decay times discussed in the PDF.

The upper-band exposure is about 1.50, which gives a first-hit probability of about 78%. The wider region has an exposure of about 0.308 and a first-hit probability of about 26.5%.

## Sensitivity shown on the page

The table varies one input at a time using the PDF’s linear estimate for the wider region. The speed row holds fragment yield fixed. In a real encounter, lower relative speed also reduces impact energy for a given fragment mass and can lower the chance of catastrophic breakup.

| Optimistic change | Approximate PDF linear R₀ |
| --- | ---: |
| Reduce cross-section to 100 m² | 8 |
| Reduce fragment lifetime to 24 years | 7 |
| Reduce lethal fragments per breakup to 30 | 9 |
| Reduce relative speed to 7.5 km/s | 23 |
| Reduce failed-satellite fraction to 0.5% | 15 |

Combining all five extremes gives about `R₀ = 0.21`. That is an edge case with every input simultaneously at its optimistic end and with omitted effects set aside. The PDF argues that individual omitted effects—missed collision avoidance, failures accumulated over replacement generations, and untracked debris—raise the estimate.

The page also reports simulator outputs quoted by the PDF: approximately `R₀ = 2,200` at 950–1,000 km, `200` at 700–750 km, and `3` at 550–600 km. They are attributed to the author’s orbital model and are not independently reproduced by the page’s simple Fermi calculation.

## Scope and caveats

- This is the PDF author’s collision-reproduction estimate, not a prediction of when a collision will occur or proof that all of LEO will become unusable.
- The simple calculation assumes uniform target density in a shell or broad region, fixed area and relative speed, a fixed fragment yield, and a fixed lifetime. In particular, `d = vτ` treats 10 km/s as a constant relative speed for the fragment’s entire lifetime and multiplies it by that lifetime as though it were straight-line travel through a static population. Debris sharing a similar orbit can have much lower relative speed, while crossing or differently inclined orbits can have higher relative speed. Real collision risk depends on orbital planes, phases, fragment velocity distributions, and the time fragments spend in populated altitudes. The calculation does not propagate orbital elements or model the detailed spatial distribution of fragments; its reproduction numbers are scenario estimates, not robust predictions of cascade growth.
- Functioning spacecraft are assumed to avoid every tracked object in the baseline; only failed satellites count as targets. The estimate does not include untracked debris in `n`.
- The PDF’s table of per-group shell maxima sums to 1,198,120, while the FCC order authorizes a maximum of 1,000,000 total satellites. Those group maxima cannot all be populated simultaneously. Accordingly, the 503,630 upper-band case and 800,000-above-600-km case are separate scenarios, not additive populations.
- The 2025 Lewis–Kessler critical-population threshold and the simple `R₀` calculation are related but distinct models. The page keeps those findings separate.

## References

- [Farah, *Can low Earth orbit hold Starmind?* (PDF v2.1)](https://drive.google.com/file/d/1H5H7UYUvWFmgTcLQhcKI7dFyGwNzO4oe/view)
- [Astraveo video: *A Million Satellites Fail a Basic Physics Test*](https://www.youtube.com/watch?v=piuEOeBkNQc)
- [FCC Order DA 26-1273](https://eu-assets.contentstack.com/v3/assets/blt23eb5bbc4124baa6/bltf4cdf2af47159e12/6b071c5f5506bb38bca5b0ec/FCC_report_and_order_on_SpaceX_Starmind_AI_constellation_11-25-2026.pdf)
- [Lewis & Kessler, *Critical Number of Spacecraft in Low Earth Orbit* (2025)](https://conference.sdo.esoc.esa.int/proceedings/sdc9/paper/305/SDC9-paper305.pdf)
- [Lewis, *Critical Sizes of Satellite Constellations* (2026 preprint)](https://arxiv.org/abs/2607.29644)
- [NASA Orbital Debris Program Office FAQ](https://orbitaldebris.jsc.nasa.gov/faq/)
- [Orbital Physics Simulator source code](https://github.com/jrfarah/orbital_physics_sim)

[Back to the main application README](README.md)
