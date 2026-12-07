# A scenario model, not a cost quote or a flight-qualified design.
# Money is in constant USD; capacity is normalized to 120 kW-equivalent racks.
class MissionCalculator
  HOURS_PER_YEAR = 8766.0
  RACK_KW = 120.0
  FINITE_FLEET_MODULE_LIMIT = 64
  ASSUMPTIONS_DATE = "30 November 2026"
  INPUTS = {
    panel_kg_m2: [3, 0.1, 100, "Solar array mass (kg/m²)", "Active array assembly mass per m², excluding the separately added structure allowance."],
    radiator_kg_m2: [5, 0.1, 200, "Radiator assembly mass (kg/m²)", "Mass per physical sheet area, including its coolant and local heat-transport assembly."],
    compute_kg_kw: [15, 0.1, 500, "Compute equipment mass (kg/IT kW)", "Compute, networking, and local power electronics; excludes the structure allowance."],
    heat_pump_kg_kw: [5, 0.1, 100, "Heat-pump assembly mass (kg/kW lifted)", "Additional refrigeration hardware per kW of base equipment heat lifted. Used only when the optional heat pump is active; not a vendor estimate."],
    battery_wh_kg: [150, 10, 1000, "Battery pack energy density (Wh/kg)", "Pack-level nameplate density; includes local battery packaging."],
    structure_percent: [30, 0, 300, "Structure and support allowance (%)", "Extra mass above arrays, radiators, batteries, and compute for deployment, shielding, bus, and structure."],
    spare_percent: [20, 0, 200, "Extra installed compute capacity (%)", "Powered spare capacity covers failed modules. Power and heat budgets include all installed capacity conservatively."],
    thermal_margin_percent: [20, 0, 200, "Radiator area margin (%)", "Extra physical radiator area beyond the ideal peak heat budget."],
    solar_degradation_percent: [2, 0, 20, "Annual solar output loss (%)", "Compound degradation. Arrays are oversized to meet output at the selected fleet replacement age."],
    reserve_minutes: [15, 0, 240, "Contingency battery reserve (minutes)", "Additional full-load backup beyond eclipse storage; normally held in reserve, with no daily recharge demand added."],
    module_kw: [10, 0.1, 1e6, "Compute capacity per module (kW)", "Installed capacity is rounded up to whole modules. A failure retires the entire modeled module."],
    payload_kg: [50_000, 100, 200_000, "Delivered payload per launch (kg)", "Illustrative net payload to the chosen orbit, not a named rocket's rated capacity. Volume constraints are excluded."],
    design_life_years: [5, 0.5, 20, "Orbital fleet replacement interval (years)", "Complete fleet replacement at this age, including arrays, radiators, batteries, and spare modules."],
    horizon_years: [10, 1, 50, "Comparison horizon (years)", "Both platforms cover the same horizon. Zero residual value is assigned at the end."],
    failure_hazard_percent: [5, 0, 100, "Module failure hazard (% per year)", "Constant independent failure hazard, not annual failure probability. No repair or replenishment between fleet replacements."],
    downtime_percent: [2, 0, 99, "Other orbital downtime (%)", "Additional lost time for communications, maneuvers, and operations, separate from hardware failures."],
    utilization_percent: [70, 1, 100, "Workload utilization (%)", "Same utilization on both platforms. Designed electrical power is charged continuously, including idle periods."],
    launch_usd_kg: [2000, 0, 100_000, "Launch delivery cost (USD/kg)", "Illustrative marginal delivered-mass price, charged on every deployment. Not a current vendor quote."],
    noncompute_usd_kg: [2000, 0, 100_000, "Non-compute space hardware (USD/kg)", "Manufacturing cost for all modeled mass except compute equipment; includes assembly in this allowance."],
    compute_usd_kw: [20_000, 0, 1e6, "Compute purchase cost (USD/IT kW)", "Same compute price for Earth and orbit, applied to installed capacity. Space-specific hardware uses the separate mass allowance."],
    orbital_ops_percent: [3, 0, 100, "Annual orbital operations (% of initial hardware)", "Ground control, connectivity, labor, and servicing allowance. Full fleet replacement is charged separately."],
    insurance_percent: [5, 0, 100, "Deployment risk allowance (%)", "Added to hardware plus launch cost on each deployment. Does not improve modeled reliability."],
    discount_percent: [8, 0, 30, "Real discount rate (%)", "Present-value discount for both spending and delivered capacity. Constant prices; no inflation escalation."],
    ground_facility_usd_kw: [8000, 0, 1e6, "Earth facility cost (USD/IT kW)", "Initial building, power, and cooling infrastructure. Compute purchase and electricity are charged separately."],
    ground_refresh_years: [5, 0.5, 20, "Earth compute replacement interval (years)", "Only compute equipment is replaced; Earth facility infrastructure remains through the comparison horizon."],
    ground_pue: [1.2, 1, 3, "Earth power usage effectiveness", "Facility electricity divided by IT electricity, at the assumed constant design load."],
    electricity_usd_kwh: [0.1, 0, 2, "Earth electricity price (USD/kWh)", "Illustrative constant delivered electricity price, not a location-specific tariff."],
    ground_availability_percent: [99, 1, 100, "Earth service availability (%)", "Combined hardware and operational availability. Routine hardware maintenance is represented by the annual cost allowance."],
    ground_ops_percent: [3, 0, 100, "Annual Earth operations (% of initial capital)", "Maintenance, labor, networking, and other non-electricity operating costs; refreshes are charged separately."]
  }.transform_values(&:freeze).freeze
  GROUPS = {
    "Engineering and launch mass" => %i[panel_kg_m2 radiator_kg_m2 compute_kg_kw heat_pump_kg_kw battery_wh_kg structure_percent spare_percent thermal_margin_percent solar_degradation_percent reserve_minutes module_kw payload_kg],
    "Lifetime, reliability, and workload" => %i[design_life_years horizon_years failure_hazard_percent downtime_percent utilization_percent],
    "Orbital costs and financing" => %i[launch_usd_kg noncompute_usd_kg compute_usd_kw orbital_ops_percent insurance_percent discount_percent],
    "Terrestrial comparison" => %i[ground_facility_usd_kw ground_refresh_years ground_pue electricity_usd_kwh ground_availability_percent ground_ops_percent]
  }.freeze
  attr_reader :inputs, :errors, :physics

  def initialize(physics:, attributes: {})
    @physics, @inputs, @errors = physics, {}, {}
    INPUTS.each do |name, (default, minimum, maximum, label, _hint)|
      raw = attributes.fetch(name, default)
      value = (raw.is_a?(String) || raw.is_a?(Numeric)) ? Float(raw, exception: false) : nil
      @errors[name] = "#{label} must be a finite number between #{minimum} and #{maximum}." unless value&.finite? && value.between?(minimum, maximum)
      @inputs[name] = value
    end
  end

  def valid?
    errors.empty? && physics.valid?
  end

  def with(overrides)
    self.class.new(physics: physics, attributes: inputs.merge(overrides))
  end

  def calculate
    raise ArgumentError, (errors.values + physics.errors.values).join(" ") unless valid?
    base = physics.calculate
    return { sized: false, reason: "A mass and cost budget requires a radiator with positive net heat rejection. Correct the thermal scenario first." } unless base[:radiator_sheet_area_m2]
    unless base[:thermal][:compatible]
      return { sized: false, reason: "The selected radiator exceeds the passive coolant or GPU temperature ceiling. Lower the radiator temperature, revise the hardware assumptions, or enable the heat-pump scenario before estimating mass and lifecycle cost." }
    end

    target_kw = physics.inputs[:it_power_kw]
    # Use decimal values for sizing so floating-point artifacts cannot add a module.
    module_kw = inputs[:module_kw].to_s.to_r
    spare_fraction = inputs[:spare_percent].to_s.to_r / 100
    required_kw = target_kw.to_s.to_r * (1 + spare_fraction)
    modules = (required_kw / module_kw).ceil
    installed_kw = (modules * module_kw).to_f
    installed_ratio = installed_kw / target_kw
    aging_factor = (1 - inputs[:solar_degradation_percent] / 100)**(-inputs[:design_life_years])
    array_area = base[:solar_area_m2] * installed_ratio * aging_factor
    radiator_area = base[:radiator_sheet_area_m2] * installed_ratio * (1 + inputs[:thermal_margin_percent] / 100)
    reserve_wh = base[:load_w] * installed_ratio * inputs[:reserve_minutes] / 60 /
      (Math.sqrt(physics.inputs[:battery_efficiency_percent] / 100) * physics.inputs[:battery_depth_percent] / 100)
    storage_wh = base[:battery_capacity_wh] * installed_ratio + reserve_wh
    masses = {
      solar_arrays: array_area * inputs[:panel_kg_m2],
      radiators: radiator_area * inputs[:radiator_kg_m2],
      compute: installed_kw * inputs[:compute_kg_kw],
      heat_pump: base[:heat_lift_w] / 1000 * installed_ratio * inputs[:heat_pump_kg_kw],
      batteries: storage_wh / inputs[:battery_wh_kg]
    }
    masses[:structure] = masses.values.sum * inputs[:structure_percent] / 100
    mass = masses.values.sum
    hardware = installed_kw * inputs[:compute_usd_kw] + (mass - masses[:compute]) * inputs[:noncompute_usd_kg]
    horizon = inputs[:horizon_years]
    deployments = deployment_times(inputs[:design_life_years])
    ground_refreshes = deployment_times(inputs[:ground_refresh_years])
    deployment_pv = deployments.sum { |time| discount(time) }
    risk_factor = 1 + inputs[:insurance_percent] / 100
    ground_compute = target_kw * inputs[:compute_usd_kw]
    ground_facility = target_kw * inputs[:ground_facility_usd_kw]
    orbital_nonlaunch_pv = hardware * risk_factor * deployment_pv
    launch_coefficient_pv = mass * risk_factor * deployment_pv
    orbital_ops_annual = hardware * inputs[:orbital_ops_percent] / 100
    ground_ops_annual = (ground_compute + ground_facility) * inputs[:ground_ops_percent] / 100
    ground_energy_annual = target_kw * inputs[:ground_pue] * HOURS_PER_YEAR * inputs[:electricity_usd_kwh]
    ground_capital_pv = ground_facility + ground_compute * ground_refreshes.sum { |time| discount(time) }
    orbital_output_pv = ground_output_pv = orbital_output = ground_output = ops_pv = ground_ops_pv = ground_energy_pv = 0.0
    hazard = inputs[:failure_hazard_percent] / 100
    life = inputs[:design_life_years]
    approximate_availability = modules > FINITE_FLEET_MODULE_LIMIT
    capacity_per_module = installed_ratio / modules
    coverage = if approximate_availability
      ->(age) { approximate_coverage_integral(age, installed_ratio, hazard) }
    else
      ->(age) { finite_fleet_coverage_integral(age, modules, capacity_per_module, hazard) }
    end
    coverage_per_cycle = coverage.call(life)
    rows = (0...horizon.ceil).map do |start|
      finish = [start + 1.0, horizon].min
      span = finish - start
      available_years = coverage_to(finish, life, coverage_per_cycle, &coverage) -
        coverage_to(start, life, coverage_per_cycle, &coverage)
      orbital_fraction = available_years / span * (1 - inputs[:downtime_percent] / 100)
      ground_fraction = inputs[:ground_availability_percent] / 100
      orbital_hours = target_kw / RACK_KW * HOURS_PER_YEAR * span * orbital_fraction * inputs[:utilization_percent] / 100
      ground_hours = target_kw / RACK_KW * HOURS_PER_YEAR * span * ground_fraction * inputs[:utilization_percent] / 100
      orbital_output += orbital_hours
      ground_output += ground_hours
      orbital_output_pv += orbital_hours * discount(finish)
      ground_output_pv += ground_hours * discount(finish)
      ops_pv += orbital_ops_annual * span * discount(finish)
      ground_ops_pv += ground_ops_annual * span * discount(finish)
      ground_energy_pv += ground_energy_annual * span * discount(finish)
      { start: start, finish: finish, orbital_availability: orbital_fraction, ground_availability: ground_fraction,
        orbital_rack_hours: orbital_hours, ground_rack_hours: ground_hours,
        deployments: deployments.count { |t| t >= start && t < finish } }
    end
    orbital_nonlaunch_pv += ops_pv
    orbital_launch_pv = launch_coefficient_pv * inputs[:launch_usd_kg]
    orbital_cost_pv = orbital_nonlaunch_pv + orbital_launch_pv
    ground_cost_pv = ground_capital_pv + ground_ops_pv + ground_energy_pv
    orbital_unit = orbital_cost_pv / orbital_output_pv
    ground_unit = ground_cost_pv / ground_output_pv
    budget_for_launch = ground_unit * orbital_output_pv - orbital_nonlaunch_pv
    launch_threshold = budget_for_launch / launch_coefficient_pv
    expected_failures = deployments.sum do |time|
      modules * failure_probability(hazard * [life, horizon - time].min)
    end
    {
      sized: true, modules: modules, installed_kw: installed_kw, installed_ratio: installed_ratio,
      array_area_m2: array_area, radiator_sheet_area_m2: radiator_area, battery_wh: storage_wh,
      reserve_wh: reserve_wh, aging_factor: aging_factor, masses: masses, initial_mass_kg: mass,
      launches_per_deployment: (mass / inputs[:payload_kg]).ceil,
      deployment_times: deployments, lifetime_launches: (mass / inputs[:payload_kg]).ceil * deployments.size,
      lifetime_mass_kg: mass * deployments.size, initial_hardware_usd: hardware,
      initial_launch_usd: mass * inputs[:launch_usd_kg],
      initial_cost_usd: (hardware + mass * inputs[:launch_usd_kg]) * risk_factor,
      annual_orbital_ops_usd: orbital_ops_annual, annual_ground_energy_usd: ground_energy_annual,
      orbital_cost_pv_usd: orbital_cost_pv, ground_cost_pv_usd: ground_cost_pv,
      orbital_hardware_pv_usd: hardware * risk_factor * deployment_pv,
      orbital_launch_pv_usd: orbital_launch_pv, orbital_ops_pv_usd: ops_pv,
      ground_capital_pv_usd: ground_capital_pv, ground_ops_pv_usd: ground_ops_pv, ground_energy_pv_usd: ground_energy_pv,
      orbital_rack_hours: orbital_output, ground_rack_hours: ground_output,
      orbital_output_pv_hours: orbital_output_pv, ground_output_pv_hours: ground_output_pv,
      orbital_usd_rack_hour: orbital_unit, ground_usd_rack_hour: ground_unit,
      cost_ratio: ground_unit.positive? ? orbital_unit / ground_unit : nil,
      break_even_launch_usd_kg: launch_threshold, expected_failures: expected_failures,
      annual_failure_probability: failure_probability(hazard), rows: rows,
      approximate_availability: approximate_availability,
      average_orbital_availability: rows.sum { |row| row[:orbital_availability] * (row[:finish] - row[:start]) } / horizon,
      launch_coefficient_pv: launch_coefficient_pv, orbital_nonlaunch_pv_usd: orbital_nonlaunch_pv
    }
  end

  def sensitivity
    [ ["Lighter / lower-cost case", 0.5], ["Current inputs", 1], ["Heavier / higher-cost case", 2] ].map do |label, factor|
      overrides = %i[panel_kg_m2 radiator_kg_m2 launch_usd_kg failure_hazard_percent].to_h do |key|
        bounds = INPUTS.fetch(key)
        [key, [[inputs[key] * factor, bounds[1]].max, bounds[2]].min]
      end
      [label, overrides, with(overrides).calculate]
    end
  end

  private

  def deployment_times(interval)
    (0...(inputs[:horizon_years] / interval).ceil).map { |i| i * interval }
  end

  def discount(time)
    (1 + inputs[:discount_percent] / 100)**(-time)
  end

  # Each complete fleet replacement resets module age and spare coverage.
  def coverage_to(time, life, coverage_per_cycle)
    cycles = (time / life).floor
    remainder = time - cycles * life
    cycles * coverage_per_cycle + yield(remainder)
  end

  def finite_fleet_coverage_integral(age, modules, capacity_per_module, hazard)
    exposure = hazard * age
    return age if exposure.zero?

    survival = Math.exp(-exposure)
    # Scale the binomial probabilities by 1/exposure to stay stable at small hazards.
    failure_power = failure_probability_per_exposure(exposure)
    failure = exposure * failure_power
    combinations = 1
    capacity_weight = 0.0
    fraction = (1..modules).sum do |failures|
      alive = modules - failures + 1
      combinations = combinations * alive / failures
      probability_per_exposure = combinations * failure_power * survival**(alive - 1)
      failure_power *= failure
      # Expected time with k alive is P(the fleet has left state k) / (k * hazard).
      # Each failure adds the state it exits to the probability's capacity weight.
      capacity_weight += [capacity_per_module, 1.0 / alive].min
      probability_per_exposure * capacity_weight
    end
    age * [fraction, 1.0].min
  end

  # Integral of min(1, installed/target * exp(-hazard * module age)).
  def approximate_coverage_integral(age, ratio, hazard)
    return age if hazard.zero?
    covered_until = Math.log(ratio) / hazard
    return age if age <= covered_until
    span = age - covered_until
    covered_until + span * failure_probability_per_exposure(hazard * span)
  end

  def failure_probability_per_exposure(x)
    # Avoid cancellation in (1-exp(-x))/x at very small exposures.
    x < 1e-5 ? 1 - x / 2 + x**2 / 6 - x**3 / 24 : (1 - Math.exp(-x)) / x
  end

  def failure_probability(x)
    x * failure_probability_per_exposure(x)
  end
end
