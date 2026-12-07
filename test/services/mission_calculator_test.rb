require "test_helper"

class MissionCalculatorTest < ActiveSupport::TestCase
  def model(physics: {}, **inputs)
    MissionCalculator.new(physics: OrbitalPowerCalculator.new(physics), attributes: inputs)
  end

  def simple(**overrides)
    model(physics: {it_power_kw: 1, overhead_factor: 1}, module_kw: 1,
      spare_percent: 0, structure_percent: 0, reserve_minutes: 0,
      thermal_margin_percent: 0, solar_degradation_percent: 0,
      panel_kg_m2: 2, radiator_kg_m2: 3, compute_kg_kw: 10,
      design_life_years: 1, horizon_years: 2, failure_hazard_percent: 0,
      downtime_percent: 0, utilization_percent: 100, discount_percent: 0,
      compute_usd_kw: 100, noncompute_usd_kg: 10, launch_usd_kg: 2,
      insurance_percent: 10, orbital_ops_percent: 10, ground_facility_usd_kw: 50,
      ground_refresh_years: 1, ground_pue: 1, electricity_usd_kwh: 0.1,
      ground_availability_percent: 100, ground_ops_percent: 0, **overrides)
  end

  test "engineering mass equals its component budget and includes reserve without eclipses" do
    m = model.calculate
    assert_in_delta m[:masses].values.sum, m[:initial_mass_kg], 1e-8
    assert_operator m[:masses][:batteries], :>, 0
    assert_operator m[:reserve_wh], :>, 0
    assert_equal m[:reserve_wh], m[:battery_wh]
    assert_operator m[:installed_kw], :>=, 120 * 1.2
    assert_equal 0, OrbitalPowerCalculator.new.calculate[:battery_capacity_wh]
  end

  test "whole modules round installed capacity up" do
    m = model(physics: {it_power_kw: 120}, module_kw: 100, spare_percent: 20).calculate
    assert_equal 2, m[:modules]
    assert_equal 200, m[:installed_kw]
  end

  test "whole modules preserve exact decimal boundaries with and without spares" do
    exact = model(physics: {it_power_kw: "100"}, module_kw: "10", spare_percent: "10").calculate
    assert_equal 11, exact[:modules]
    assert_equal 110, exact[:installed_kw]

    above = model(physics: {it_power_kw: "100.000000001"}, module_kw: "10", spare_percent: "10").calculate
    assert_equal 12, above[:modules]

    fractional = model(physics: {it_power_kw: "4.2"}, module_kw: "0.7", spare_percent: 0).calculate
    assert_equal 6, fractional[:modules]
    assert_equal 4.2, fractional[:installed_kw]
  end

  test "solar degradation sizing meets the required output at fleet retirement" do
    calculator = model(solar_degradation_percent: 10, design_life_years: 5)
    m = calculator.calculate
    original = calculator.physics.calculate[:solar_area_m2]
    assert_in_delta original * m[:installed_ratio], m[:array_area_m2] * 0.9**5, 1e-8
  end

  test "two sided radiator mass uses sheet area not total emitting surface" do
    one = model.calculate
    two = model(physics: {radiating_sides: 2}).calculate
    assert_in_delta one[:masses][:radiators] / 2, two[:masses][:radiators], 1e-8
    assert_equal one[:masses][:solar_arrays], two[:masses][:solar_arrays]
  end

  test "launches are rounded per deployment and exclude replacement at horizon endpoint" do
    m = simple(payload_kg: 100).calculate
    assert_equal [0, 1], m[:deployment_times]
    assert_equal (m[:initial_mass_kg] / 100).ceil * 2, m[:lifetime_launches]
    partial = simple(horizon_years: 2.5).calculate
    assert_equal [0, 1, 2], partial[:deployment_times]
    assert_equal 0.5, partial[:rows].last[:finish] - partial[:rows].last[:start]
    assert_equal 3, partial[:rows].sum { |row| row[:deployments] }
  end

  test "independent failure integration matches the exponential survival integral" do
    m = simple(design_life_years: 2, failure_hazard_percent: 100).calculate
    assert_in_delta (1 - Math.exp(-2)) / 2, m[:average_orbital_availability], 1e-12
    assert_in_delta 1 - Math.exp(-1), m[:rows][0][:orbital_availability], 1e-12
    assert_in_delta Math.exp(-1) - Math.exp(-2), m[:rows][1][:orbital_availability], 1e-12
    assert_in_delta 1 - Math.exp(-1), m[:annual_failure_probability], 1e-12
  end

  test "one oversized module only delivers compute while it survives" do
    m = simple(module_kw: 2, failure_hazard_percent: 50, horizon_years: 1).calculate
    expected = (1 - Math.exp(-0.5)) / 0.5
    assert_equal 1, m[:modules]
    assert_in_delta expected, m[:average_orbital_availability], 1e-12
    assert_in_delta expected * 8766 / 120, m[:orbital_rack_hours], 1e-12
    assert_in_delta m[:orbital_cost_pv_usd] / m[:orbital_rack_hours], m[:orbital_usd_rack_hour], 1e-12
  end

  test "one surviving module can cover the target in a two-module fleet" do
    m = simple(spare_percent: 100, failure_hazard_percent: 10, design_life_years: 5, horizon_years: 5).calculate
    expected = 2 * (1 - Math.exp(-0.5)) / 0.5 - (1 - Math.exp(-1))
    assert_in_delta expected, m[:average_orbital_availability], 1e-12
    assert_equal 2, m[:modules]
  end

  test "partial spare capacity only covers part of the target after a failure" do
    m = model(physics: {it_power_kw: 4}, module_kw: 3, spare_percent: 0, downtime_percent: 0,
      failure_hazard_percent: 100, design_life_years: 1, horizon_years: 2).calculate
    expected = 1.5 * (1 - Math.exp(-1)) - 0.5 * (1 - Math.exp(-2)) / 2
    assert_equal 2, m[:modules]
    m[:rows].each { |row| assert_in_delta expected, row[:orbital_availability], 1e-12 }
  end

  test "fleets above the finite calculation limit use the labeled approximation" do
    result_for = ->(modules) do
      model(physics: {it_power_kw: modules}, module_kw: 1, spare_percent: 0, downtime_percent: 0,
        failure_hazard_percent: 50, horizon_years: 1).calculate
    end
    limit = MissionCalculator::FINITE_FLEET_MODULE_LIMIT
    exact = result_for.call(limit)
    approximate = result_for.call(limit + 1)
    assert_not exact[:approximate_availability]
    assert approximate[:approximate_availability]
    expected = (1 - Math.exp(-0.5)) / 0.5
    assert_in_delta expected, exact[:average_orbital_availability], 1e-12
    assert_in_delta expected, approximate[:average_orbital_availability], 1e-12
  end

  test "tiny positive failure hazards approach the zero failure result without division by zero" do
    zero = simple.calculate
    tiny = simple(failure_hazard_percent: 1e-20).calculate
    assert_in_delta 1, tiny[:average_orbital_availability], 1e-12
    assert_in_delta zero[:orbital_usd_rack_hour], tiny[:orbital_usd_rack_hour], 1e-12
    assert_operator tiny[:annual_failure_probability], :>, 0
    assert tiny[:orbital_usd_rack_hour].finite?
  end

  test "fleet replacement restores availability and resets independent failures" do
    m = simple(failure_hazard_percent: 100, design_life_years: 2, horizon_years: 4).calculate
    assert_in_delta m[:rows][0][:orbital_availability], m[:rows][2][:orbital_availability], 1e-12
    assert_in_delta m[:rows][1][:orbital_availability], m[:rows][3][:orbital_availability], 1e-12
    assert_in_delta 2 * (1 - Math.exp(-2)), m[:expected_failures], 1e-12
  end

  test "zero discount cashflow closes independently for both platforms" do
    calculator = simple
    m = calculator.calculate
    base = calculator.physics.calculate
    noncompute_mass = base[:solar_area_m2] * 2 + base[:radiator_sheet_area_m2] * 3
    hardware = 100 + noncompute_mass * 10
    launch = (noncompute_mass + 10) * 2
    expected_orbit = 2 * (hardware + launch) * 1.1 + 2 * hardware * 0.1
    expected_earth = 50 + 2 * 100 + 2 * 8766 * 0.1
    assert_in_delta expected_orbit, m[:orbital_cost_pv_usd], 1e-8
    assert_in_delta expected_earth, m[:ground_cost_pv_usd], 1e-8
    assert_in_delta 2 * 8766 / 120.0, m[:orbital_rack_hours], 1e-8
    assert_equal m[:orbital_rack_hours], m[:ground_rack_hours]
    assert_in_delta expected_orbit / m[:orbital_rack_hours], m[:orbital_usd_rack_hour], 1e-8
  end

  test "break even launch price actually equalizes costs including deployment risk" do
    calculator = simple
    threshold = calculator.calculate[:break_even_launch_usd_kg]
    assert_operator threshold, :>, 0
    m = calculator.with(launch_usd_kg: threshold).calculate
    assert_in_delta m[:ground_usd_rack_hour], m[:orbital_usd_rack_hour], 1e-10
    higher = calculator.with(launch_usd_kg: threshold + 1).calculate
    assert_operator higher[:orbital_usd_rack_hour], :>, higher[:ground_usd_rack_hour]
  end

  test "negative break even threshold means free launch still cannot match" do
    m = simple(noncompute_usd_kg: 100_000, launch_usd_kg: 0).calculate
    assert_operator m[:break_even_launch_usd_kg], :<, 0
    assert_operator m[:orbital_usd_rack_hour], :>, m[:ground_usd_rack_hour]
  end

  test "discounted output uses the same timing convention as annual operating costs" do
    m = simple(discount_percent: 10).calculate
    annual_hours = 8766 / 120.0
    assert_in_delta annual_hours / 1.1 + annual_hours / 1.1**2, m[:orbital_output_pv_hours], 1e-10
    expected_launch = m[:initial_launch_usd] * 1.1 * (1 + 1 / 1.1)
    assert_in_delta expected_launch, m[:orbital_launch_pv_usd], 1e-10
  end

  test "cost components sum to lifecycle totals" do
    m = model.calculate
    assert_in_delta m[:orbital_cost_pv_usd], m.values_at(:orbital_hardware_pv_usd, :orbital_launch_pv_usd, :orbital_ops_pv_usd).sum, 1e-6
    assert_in_delta m[:ground_cost_pv_usd], m.values_at(:ground_capital_pv_usd, :ground_ops_pv_usd, :ground_energy_pv_usd).sum, 1e-6
  end

  test "unsized radiator blocks engineering and economics instead of fabricating zero mass" do
    m = model(physics: {absorbed_flux_w_m2: 1500}).calculate
    assert_equal false, m[:sized]
    assert_not m.key?(:initial_mass_kg)
    assert_not m.key?(:orbital_usd_rack_hour)
  end

  test "passive thermal incompatibility blocks economics and heat-pump hardware is included when enabled" do
    blocked = model(physics: {radiator_temperature_c: 63}).calculate
    assert_equal false, blocked[:sized]
    assert_not blocked.key?(:orbital_usd_rack_hour)
    physics = {radiator_temperature_c: 63, heat_pump_enabled: 1}
    calculator = model(physics: physics)
    r = calculator.calculate
    base = calculator.physics.calculate
    assert_equal true, r[:sized]
    assert_operator r[:masses][:heat_pump], :>, 0
    assert_in_delta base[:heat_lift_w] / 1000 * r[:installed_ratio] * calculator.inputs[:heat_pump_kg_kw], r[:masses][:heat_pump], 1e-8
    heavier = calculator.with(heat_pump_kg_kw: calculator.inputs[:heat_pump_kg_kw] * 2).calculate
    assert_operator heavier[:initial_mass_kg], :>, r[:initial_mass_kg]
    assert_operator heavier[:orbital_cost_pv_usd], :>, r[:orbital_cost_pv_usd]
  end

  test "malformed and nonfinite mission assumptions are rejected" do
    [nil, '', 'abc', '1e309', Float::NAN, Float::INFINITY, [], {}, -1].each do |raw|
      calculator = model(launch_usd_kg: raw)
      assert_not calculator.valid?
      assert_raises(ArgumentError) { calculator.calculate }
    end
  end

  test "every assumption boundary yields finite sized outputs" do
    MissionCalculator::INPUTS.each do |key, (_, minimum, maximum, _, _)|
      [minimum, maximum].each do |value|
        calculator = model(key => value)
        assert calculator.valid?, "Rejected #{key}=#{value}"
        calculator.calculate.each do |name, number|
          assert number.finite?, "#{key}=#{value} made #{name} nonfinite" if number.is_a?(Numeric)
        end
      end
    end
  end
end
