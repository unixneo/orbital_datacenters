class FleetDesign
  EARTH_GM_KM3_S2 = 398_600.435507
  CARRIED_POWER_INPUTS = (OrbitalPowerCalculator::INPUTS.keys - %i[orbit_period_minutes sunlight_percent]).freeze

  def self.spacecraft_count(target_kw, spacecraft_kw)
    (target_kw.to_r / spacecraft_kw.to_r).ceil
  end

  def self.size(target_kw:, spacecraft_kw:, altitude_km:, beta_degrees:, power_inputs: {})
    spacecraft = spacecraft_count(target_kw, spacecraft_kw)
    orbit = circular_orbit(altitude_km, beta_degrees)
    # All spacecraft are sized at their full capacity, including the last unit.
    power_inputs = power_inputs.merge(orbit, it_power_kw: spacecraft_kw)
    physics = OrbitalPowerCalculator.new(power_inputs).calculate
    radiator_area = physics.fetch(:radiator_sheet_area_m2)

    {
      spacecraft: spacecraft, altitude_km: altitude_km, beta_degrees: beta_degrees, power_inputs: power_inputs,
      target_it_w: target_kw * 1000,
      installed_it_w: physics.fetch(:it_power_w) * spacecraft,
      spacecraft_physics: physics,
      fleet_solar_m2: physics.fetch(:solar_area_m2) * spacecraft,
      fleet_radiator_m2: radiator_area && radiator_area * spacecraft,
      fleet_battery_wh: physics.fetch(:battery_capacity_wh) * spacecraft
    }
  end

  def self.circular_orbit(altitude_km, sun_beta_degrees)
    earth_radius = CascadeEstimate::EARTH_RADIUS_KM
    radius = earth_radius + altitude_km
    period_minutes = 2 * Math::PI * Math.sqrt(radius**3 / EARTH_GM_KM3_S2) / 60

    # Cylindrical Earth shadow. If the Sun is high enough above the plane,
    # the spacecraft passes outside the shadow even on the far side of Earth.
    cos_beta = Math.cos(sun_beta_degrees * Math::PI / 180)
    shadow_edge = Math.sqrt(1 - (earth_radius.fdiv(radius))**2)
    eclipse_fraction = cos_beta > shadow_edge ? Math.acos(shadow_edge / cos_beta) / Math::PI : 0

    {orbit_period_minutes: period_minutes, sunlight_percent: (1 - eclipse_fraction) * 100}
  end
end
