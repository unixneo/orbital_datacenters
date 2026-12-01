class CascadeEstimate
  SECONDS_PER_YEAR = 31_500_000.0
  TARGET_AREA_M2 = 400.0
  LETHAL_FRAGMENTS_PER_COLLISION = 100.0
  RELATIVE_SPEED_KM_S = 10.0

  SCENARIOS = [
    {
      key: :upper_band,
      name: "Dense upper shell · 946–1,002 km",
      satellites: 503_630,
      failed_fraction: 0.01,
      mean_radius_km: 7_345,
      thickness_km: 56,
      fragment_lifetime_years: 90,
      note: "SpaceX’s filed maximum for shells 5–6; only 1% failed satellites count as targets."
    },
    {
      key: :spread_region,
      name: "Fragments spread across 600–1,100 km",
      satellites: 800_000,
      failed_fraction: 0.01,
      mean_radius_km: 7_221,
      thickness_km: 500,
      fragment_lifetime_years: 100,
      note: "Approximate population above 600 km required by the FCC deployment milestones."
    }
  ].freeze

  def self.scenarios
    SCENARIOS.map do |scenario|
      volume_km3 = 4 * Math::PI * scenario[:mean_radius_km]**2 * scenario[:thickness_km]
      failed_satellites = scenario[:satellites] * scenario[:failed_fraction]
      density_per_km3 = failed_satellites / volume_km3
      distance_km = RELATIVE_SPEED_KM_S * SECONDS_PER_YEAR * scenario[:fragment_lifetime_years]
      target_area_km2 = TARGET_AREA_M2 / 1_000_000
      collision_exposure = density_per_km3 * target_area_km2 * distance_km
      first_hit_probability = 1 - Math.exp(-collision_exposure)
      scenario.merge(
        volume_km3: volume_km3,
        failed_satellites: failed_satellites,
        density_per_km3: density_per_km3,
        distance_km: distance_km,
        target_area_km2: target_area_km2,
        collision_exposure: collision_exposure,
        reproduction_number: LETHAL_FRAGMENTS_PER_COLLISION * collision_exposure,
        first_hit_probability: first_hit_probability,
        first_hit_reproduction_number: LETHAL_FRAGMENTS_PER_COLLISION * first_hit_probability
      )
    end
  end

  def self.optimistic_cases
    base = scenarios.last[:reproduction_number]
    [
      ["100 m² cross-section", 100.0 / TARGET_AREA_M2],
      ["24-year fragment lifetime", 24.0 / 100],
      ["30 lethal fragments per collision", 30.0 / LETHAL_FRAGMENTS_PER_COLLISION],
      ["7.5 km/s relative speed", 7.5 / RELATIVE_SPEED_KM_S],
      ["0.5% failed satellites", 0.5 / 1.0]
    ].map { |label, factor| [label, base * factor] }
  end

  def self.all_optimistic_extremes
    optimistic_cases.reduce(scenarios.last[:reproduction_number]) do |estimate, (_label, individual_estimate)|
      estimate * (individual_estimate / scenarios.last[:reproduction_number])
    end
  end
end
