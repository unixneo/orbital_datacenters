class CascadeEstimate
  SECONDS_PER_YEAR = 365.25 * 86_400
  METERS_PER_KM = 1_000
  EARTH_RADIUS_KM = 6_371

  # Farah v2.1, §§2, 4, 5 and 7. These are scenario inputs, not measurements.
  AUTHORIZED_TOTAL = 1_000_000
  FILED_GROUPS = [
    {shells: "1–2", lower_km: 550, upper_km: 585, ceiling: 199_880}.freeze,
    {shells: "3–4", lower_km: 686, upper_km: 744, ceiling: 494_610}.freeze,
    {shells: "5–6", lower_km: 946, upper_km: 1_002, ceiling: 503_630}.freeze
  ].freeze
  CENTRAL = {failed_fraction: 0.01, area_m2: 400, relative_speed_m_s: 10_000, fragment_yield: 100}.freeze
  DRAG_PROXY = {anchor_years: 1.2, anchor_km: 550, evaluation_km: 975, factor_per_100_km: 2.75}.freeze
  UPPER_LIFETIME_YEARS = DRAG_PROXY[:anchor_years] * DRAG_PROXY[:factor_per_100_km]**
    ((DRAG_PROXY[:evaluation_km] - DRAG_PROXY[:anchor_km]) / 100.0)
  OPTIMISTIC = {area_m2: 100, lifetime_years: 24, fragment_yield: 30, relative_speed_m_s: 7_500, failed_fraction: 0.005}.freeze
  LONG_LIFETIME_YEARS = 300

  def self.scenarios
    upper = FILED_GROUPS.last
    [
      calculate(**CENTRAL, lower_km: upper[:lower_km], upper_km: upper[:upper_km],
        satellites: upper[:ceiling], lifetime_years: UPPER_LIFETIME_YEARS),
      calculate(**CENTRAL, lower_km: 600, upper_km: 1_100, satellites: 800_000, lifetime_years: 100)
    ]
  end

  def self.calculate(lower_km:, upper_km:, satellites:, failed_fraction:, area_m2:, relative_speed_m_s:, lifetime_years:, fragment_yield:)
    inner_m = (EARTH_RADIUS_KM + lower_km) * METERS_PER_KM
    outer_m = (EARTH_RADIUS_KM + upper_km) * METERS_PER_KM
    thickness_m = outer_m - inner_m
    mean_radius_m = (inner_m + outer_m) / 2.0
    # Factoring the difference of cubes avoids cancellation for thin shells.
    volume_m3 = 4 * Math::PI / 3 * thickness_m * (outer_m**2 + outer_m * inner_m + inner_m**2)
    thin_volume_m3 = 4 * Math::PI * mean_radius_m**2 * thickness_m
    failed_satellites = satellites * failed_fraction
    density_m3 = failed_satellites / volume_m3
    lifetime_s = lifetime_years * SECONDS_PER_YEAR
    relative_distance_m = relative_speed_m_s * lifetime_s
    exposure = density_m3 * area_m2 * relative_distance_m
    probability = first_hit_probability(exposure)

    {
      inputs: {lower_km: lower_km, upper_km: upper_km, satellites: satellites, failed_fraction: failed_fraction,
        area_m2: area_m2, relative_speed_m_s: relative_speed_m_s, lifetime_years: lifetime_years, fragment_yield: fragment_yield},
      mean_radius_m: mean_radius_m, thickness_m: thickness_m, volume_m3: volume_m3, thin_volume_m3: thin_volume_m3,
      failed_satellites: failed_satellites, density_m3: density_m3, lifetime_s: lifetime_s, relative_distance_m: relative_distance_m,
      exposure: exposure, probability: probability, linear: fragment_yield * exposure, first_hit: fragment_yield * probability
    }
  end

  def self.first_hit_probability(exposure)
    # Equivalent to 1 − exp(−λ), without subtracting near-equal numbers at small λ.
    return 2 * Math.exp(-exposure / 2) * Math.sinh(exposure / 2) if exposure < 1

    1 - Math.exp(-exposure)
  end

  def self.sensitivity(baseline)
    inputs = baseline.fetch(:inputs)
    rows = [[:central, baseline]]
    OPTIMISTIC.each { |key, value| rows << [key, calculate(**inputs.merge(key => value))] }
    rows << [:combined, calculate(**inputs.merge(OPTIMISTIC))]
    rows << [:long_lifetime, calculate(**inputs.merge(lifetime_years: LONG_LIFETIME_YEARS))]
    rows
  end

  def self.thresholds(result)
    yield_count = result[:inputs][:fragment_yield]
    exposures = {linear: 1.0 / yield_count}
    # At yield = 1 the first-hit expectation only approaches unity asymptotically.
    exposures[:first_hit] = -Math.log(1 - 1.0 / yield_count) if yield_count > 1
    exposures.transform_values do |critical_exposure|
      scale = critical_exposure / result[:exposure]
      {
        failed_satellites: result[:failed_satellites] * scale,
        lifetime_years: result[:inputs][:lifetime_years] * scale,
        area_m2: result[:inputs][:area_m2] * scale
      }
    end
  end
end
