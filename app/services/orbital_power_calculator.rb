# Steady-load energy balance at Earth's distance from the Sun.
# Areas distinguish active collectors, emitting surfaces, and radiator sheets.
class OrbitalPowerCalculator
  SOLAR_IRRADIANCE_W_M2 = 1361.0
  STEFAN_BOLTZMANN = 5.670374419e-8
  ISS_EATCS_HEAT_REJECTION_W = 70_000.0

  # Default, minimum, maximum, user-facing label. Percentages use 0–100 units.
  INPUTS = {
    it_power_kw: [120, 1, 1e9, "IT power (kW)"],
    overhead_factor: [1.15, 1, 3, "System overhead multiplier"],
    solar_efficiency_percent: [30, 1, 60, "Solar cell efficiency (%)"],
    array_derating_percent: [85, 1, 100, "Array delivery factor (%)"],
    incidence_degrees: [0, 0, 85, "Sun incidence angle (degrees)"],
    sunlight_percent: [100, 10, 100, "Time in sunlight (%)"],
    orbit_period_minutes: [95, 1, 1440, "Orbit period (minutes)"],
    battery_efficiency_percent: [90, 10, 100, "Battery round-trip efficiency (%)"],
    battery_depth_percent: [80, 10, 100, "Battery usable depth (%)"],
    radiator_temperature_c: [40, -100, 200, "Radiator surface temperature (°C)"],
    emissivity: [0.9, 0.01, 1, "Infrared emissivity"],
    sink_temperature_k: [3, 0, 400, "Effective radiative sink (K)"],
    absorbed_flux_w_m2: [0, 0, 1500, "Additional absorbed heat per emitting face (W/m²)"],
    radiating_sides: [1, 1, 2, "Radiating sides"],
    radiator_view_percent: [100, 0, 100, "Effective radiator exposure (%)", "Use 0 for no exposure, or 0.001–100%. The remaining face area is assumed to see surfaces at its own temperature, with zero net exchange."],
    gpu_junction_limit_c: [90, 20, 150, "GPU junction ceiling (°C)", "Illustrative hardware ceiling, not a qualified rating for a particular GPU."],
    coolant_supply_limit_c: [45, -20, 100, "Coolant inlet ceiling (°C)", "Maximum coolant temperature entering the cold plates. This is a scenario assumption, not a vendor specification."],
    junction_to_coolant_delta_k: [25, 1, 80, "Junction-to-hot-coolant rise (K)", "Assumed junction rise above the hottest coolant. A lumped worst-case thermal drop at the selected load, not a measured thermal resistance."],
    coolant_rise_k: [10, 1, 50, "Coolant rise across equipment (K)", "Hot return minus cold supply. Combined with heat capacity, this determines the required mass flow."],
    coolant_to_radiator_delta_k: [5, 1, 50, "Heat-transfer approach (K)", "Passive coolant supply is this much warmer than the radiator. With a heat pump, this same approach is used at both cycle heat exchangers."],
    coolant_specific_heat_j_kg_k: [4000, 500, 5000, "Coolant heat capacity (J/kg/K)", "Illustrative constant single-phase fluid property. Flow sizing excludes freezing, boiling, pressure drop, and pump curves."],
    heat_pump_enabled: [0, 0, 1, "Allow a heat pump", "Optional temperature lift when passive transport exceeds the selected hardware ceilings. It is bypassed when the passive path works."],
    heat_pump_carnot_percent: [35, 1, 100, "Heat-pump fraction of Carnot COP (%)", "Illustrative fraction of the ideal cooling COP. This is not evidence of a space-qualified machine at the selected temperature lift."]
  }.transform_values(&:freeze).freeze
  PRESETS = { "One AI rack" => 120, "1 MW cluster" => 1000, "1 GW facility" => 1_000_000,
              "1 TW scenario" => 1_000_000_000 }.freeze
  attr_reader :inputs, :errors

  def initialize(attributes = {})
    @inputs = {}
    @errors = {}
    INPUTS.each do |name, (default, minimum, maximum, label)|
      raw = attributes.fetch(name, default)
      value = (raw.is_a?(Numeric) || raw.is_a?(String)) ? Float(raw, exception: false) : nil
      discrete = {radiating_sides: [1, 2], heat_pump_enabled: [0, 1]}[name]
      tiny_exposure = name == :radiator_view_percent && value&.finite? && value.positive? && value < 0.001
      if !value&.finite? || !value.between?(minimum, maximum) || (discrete && !discrete.include?(value)) || tiny_exposure
        bounds = tiny_exposure ? "0 or between 0.001 and 100" : discrete ? discrete.join(" or ") : "a number between #{minimum} and #{maximum}"
        @errors[name] = "#{label} must be #{bounds}."
      end
      @inputs[name] = value
    end
  end

  def valid?
    errors.empty?
  end

  def calculate
    raise ArgumentError, errors.values.join(" ") unless valid?
    thermal = thermal_budget
    load_w = thermal[:base_load_w] + thermal[:heat_pump_power_w]
    sunlight = inputs[:sunlight_percent] / 100.0
    storage_efficiency = inputs[:battery_efficiency_percent] / 100.0
    # Equal charge/discharge efficiencies; their product is round-trip efficiency.
    leg_efficiency = Math.sqrt(storage_efficiency)
    eclipse_hours = inputs[:orbit_period_minutes] / 60.0 * (1 - sunlight)
    charge_power_w = load_w * (1 - sunlight) / (sunlight * storage_efficiency)
    array_power_w = load_w + charge_power_w
    delivered_flux = SOLAR_IRRADIANCE_W_M2 * inputs[:solar_efficiency_percent] / 100 *
      inputs[:array_derating_percent] / 100 * Math.cos(inputs[:incidence_degrees] * Math::PI / 180)
    heat_sun_w = load_w + charge_power_w * (1 - leg_efficiency)
    heat_eclipse_w = sunlight == 1 ? load_w : load_w / leg_efficiency
    heat_peak_w = [heat_sun_w, heat_eclipse_w].max
    flux = net_radiative_flux(inputs[:radiator_temperature_c])
    emitting_area = flux.positive? ? heat_peak_w / flux : nil
    {
      it_power_w: inputs[:it_power_kw] * 1000,
      base_load_w: thermal[:base_load_w],
      heat_pump_power_w: thermal[:heat_pump_power_w],
      heat_lift_w: thermal[:heat_pump_active] ? thermal[:base_load_w] : 0,
      thermal: thermal,
      load_w: load_w,
      array_power_w: array_power_w,
      delivered_solar_flux_w_m2: delivered_flux,
      solar_area_m2: array_power_w / delivered_flux,
      eclipse_minutes: eclipse_hours * 60,
      eclipse_energy_wh: load_w * eclipse_hours,
      battery_capacity_wh: load_w * eclipse_hours / (leg_efficiency * inputs[:battery_depth_percent] / 100),
      battery_average_loss_w: load_w * (1 - sunlight) * (1 / storage_efficiency - 1),
      heat_sun_w: heat_sun_w,
      heat_eclipse_w: heat_eclipse_w,
      heat_peak_w: heat_peak_w,
      net_radiative_flux_w_m2: flux,
      radiator_emitting_area_m2: emitting_area,
      radiator_sheet_area_m2: emitting_area && emitting_area / inputs[:radiating_sides],
      iss_heat_capacity_equivalents: heat_peak_w / ISS_EATCS_HEAT_REJECTION_W,
      solar_incident_power_w: array_power_w / delivered_flux * SOLAR_IRRADIANCE_W_M2 *
        Math.cos(inputs[:incidence_degrees] * Math::PI / 180)
    }
  end

  def net_radiative_flux(temperature_c)
    kelvin = temperature_c + 273.15
    inputs[:radiator_view_percent] / 100 * inputs[:emissivity] * STEFAN_BOLTZMANN * (kelvin**4 - inputs[:sink_temperature_k]**4) -
      inputs[:absorbed_flux_w_m2]
  end

  def thermal_budget(temperature_c = inputs[:radiator_temperature_c])
    approach = inputs[:coolant_to_radiator_delta_k]
    rise = inputs[:coolant_rise_k]
    junction_delta = inputs[:junction_to_coolant_delta_k]
    supply_ceiling = [inputs[:coolant_supply_limit_c], inputs[:gpu_junction_limit_c] - junction_delta - rise].min
    passive_ceiling = supply_ceiling - approach
    passive_compatible = temperature_c <= passive_ceiling
    active = inputs[:heat_pump_enabled] == 1 && !passive_compatible
    supply = active ? supply_ceiling : temperature_c + approach
    return_temperature = supply + rise
    junction = return_temperature + junction_delta
    base_load = inputs[:it_power_kw] * 1000 * inputs[:overhead_factor]
    cold_k = supply - approach + 273.15 if active
    hot_k = temperature_c + approach + 273.15 if active
    carnot_cop = cold_k / (hot_k - cold_k) if active
    cooling_cop = carnot_cop * inputs[:heat_pump_carnot_percent] / 100 if active
    work = active ? base_load / cooling_cop : 0.0
    {
      passive_radiator_ceiling_c: passive_ceiling, passive_compatible: passive_compatible,
      compatible: passive_compatible || active, heat_pump_active: active,
      coolant_supply_c: supply, coolant_return_c: return_temperature,
      estimated_junction_c: junction,
      junction_headroom_k: inputs[:gpu_junction_limit_c] - junction,
      inlet_headroom_k: inputs[:coolant_supply_limit_c] - supply,
      evaporator_k: cold_k, condenser_k: hot_k, carnot_cooling_cop: carnot_cop,
      cooling_cop: cooling_cop, heat_pump_power_w: work, base_load_w: base_load,
      coolant_flow_kg_s: base_load / (inputs[:coolant_specific_heat_j_kg_k] * rise)
    }
  end

  def with(overrides)
    self.class.new(inputs.merge(overrides))
  end
end
