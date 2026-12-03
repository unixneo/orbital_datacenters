class EnergyScale
  SOLAR_LUMINOSITY_W = 3.828e26 # IAU 2015 Resolution B3 nominal value
  WORLD_PRIMARY_ENERGY_EJ = 670 # IEA World Energy Outlook 2026, 2025 estimate
  WORLD_ENERGY_YEAR = 2025
  WORLD_AVERAGE_POWER_W = WORLD_PRIMARY_ENERGY_EJ * 1e18 / (365 * 86_400)
  ORBITAL_IT_POWER_W = 1e12
  SOLAR_FRACTION = 1e-6
  SOLAR_TARGET_POWER_W = SOLAR_LUMINOSITY_W * SOLAR_FRACTION
  COLLECTOR_EFFICIENCY = 0.30
  EARTH_SURFACE_AREA_M2 = 4 * Math::PI * 6_371_000**2

  def self.kardashev_rating(power_w)
    (Math.log10(power_w) - 6) / 10
  end

  def self.type_power_w(level)
    10.0**(6 + 10 * level)
  end

  def self.collector_area_m2(efficiency)
    SOLAR_TARGET_POWER_W / (OrbitalPowerCalculator::SOLAR_IRRADIANCE_W_M2 * efficiency)
  end
end
