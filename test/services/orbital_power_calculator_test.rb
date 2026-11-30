require "test_helper"

class OrbitalPowerCalculatorTest < ActiveSupport::TestCase
  def result(**inputs)
    OrbitalPowerCalculator.new(inputs).calculate
  end

  test "default rack matches independently evaluated solar and radiation budgets" do
    r = result
    assert_in_delta 138_000, r[:load_w], 1e-8
    assert_in_delta 347.055, r[:delivered_solar_flux_w_m2], 1e-8
    assert_in_delta 138_000 / 347.055, r[:solar_area_m2], 1e-8
    cooling_flux = 0.9 * 5.670374419e-8 * ((40 + 273.15)**4 - 3**4)
    assert_in_delta cooling_flux, r[:net_radiative_flux_w_m2], 1e-8
    assert_in_delta 138_000 / cooling_flux, r[:radiator_sheet_area_m2], 1e-8
    assert_in_delta 138_000 / 70_000.0, r[:iss_heat_capacity_equivalents], 1e-8
  end

  test "continuous sunlight needs no modeled storage or battery loss" do
    r = result(sunlight_percent: 100)
    assert_equal 0, r[:eclipse_minutes]
    assert_equal 0, r[:battery_capacity_wh]
    assert_equal 0, r[:battery_average_loss_w]
    assert_equal r[:load_w], r[:array_power_w]
    assert_equal r[:load_w], r[:heat_peak_w]
  end

  test "eclipse budget closes energy conservation across an orbit" do
    # 1 kW load, half an hour of sunlight, half an hour eclipse.
    r = result(it_power_kw: 1, overhead_factor: 1, sunlight_percent: 50,
      orbit_period_minutes: 60, battery_efficiency_percent: 81, battery_depth_percent: 80)
    assert_in_delta 30, r[:eclipse_minutes], 1e-10
    assert_in_delta 500, r[:eclipse_energy_wh], 1e-10
    assert_in_delta 500 / (0.9 * 0.8), r[:battery_capacity_wh], 1e-10
    assert_in_delta 1000 + 1000 / 0.81, r[:array_power_w], 1e-10
    generated_wh = r[:array_power_w] * 0.5
    heat_wh = r[:heat_sun_w] * 0.5 + r[:heat_eclipse_w] * 0.5
    assert_in_delta generated_wh, heat_wh, 1e-10
    assert_in_delta generated_wh - 1000, r[:battery_average_loss_w], 1e-10
    assert_equal [r[:heat_sun_w], r[:heat_eclipse_w]].max, r[:heat_peak_w]
  end

  test "radiator is sized for the hotter phase at both low and high sunlight fractions" do
    [10, 50, 62, 99].each do |sunlight|
      r = result(sunlight_percent: sunlight)
      rejected = r[:net_radiative_flux_w_m2] * r[:radiator_emitting_area_m2]
      assert_operator rejected + 1e-6, :>=, r[:heat_sun_w]
      assert_operator rejected + 1e-6, :>=, r[:heat_eclipse_w]
    end
  end

  test "perfect storage efficiency adds energy capacity but no loss heat" do
    r = result(sunlight_percent: 50, battery_efficiency_percent: 100)
    assert_in_delta r[:load_w] * 2, r[:array_power_w], 1e-8
    assert_equal r[:load_w], r[:heat_peak_w]
    assert_equal 0, r[:battery_average_loss_w]
  end

  test "a sixty degree panel incidence doubles collector area" do
    assert_in_delta result[:solar_area_m2] * 2, result(incidence_degrees: 60)[:solar_area_m2], 1e-8
  end

  test "two exposed sides halve sheet area without changing emitting area" do
    one, two = result, result(radiating_sides: 2)
    assert_equal one[:radiator_emitting_area_m2], two[:radiator_emitting_area_m2]
    assert_equal one[:radiator_sheet_area_m2] / 2, two[:radiator_sheet_area_m2]
  end

  test "passive temperature chain keeps junction coolant and surface distinct" do
    thermal = result[:thermal]
    assert_equal true, thermal[:compatible]
    assert_equal false, thermal[:heat_pump_active]
    assert_equal 45, thermal[:coolant_supply_c]
    assert_equal 55, thermal[:coolant_return_c]
    assert_equal 80, thermal[:estimated_junction_c]
    assert_equal 40, thermal[:passive_radiator_ceiling_c]
    assert_equal 10, thermal[:junction_headroom_k]
    assert_in_delta 3.45, thermal[:coolant_flow_kg_s], 1e-10
  end

  test "hot radiator area alone does not establish passive transport compatibility" do
    r = result(radiator_temperature_c: 63, radiating_sides: 2)
    assert_in_delta 105.8918, r[:radiator_sheet_area_m2], 0.001
    assert_equal false, r[:thermal][:compatible]
    assert_equal 0, r[:heat_pump_power_w]
    assert_operator r[:thermal][:inlet_headroom_k], :<, 0
    assert_operator r[:thermal][:junction_headroom_k], :<, 0
    qualified = result(radiator_temperature_c: 63, coolant_supply_limit_c: 70, gpu_junction_limit_c: 110)
    assert_equal true, qualified[:thermal][:compatible]
  end

  test "either the junction or coolant inlet can constrain the passive ceiling" do
    thermal = result(gpu_junction_limit_c: 75, coolant_supply_limit_c: 100)[:thermal]
    assert_equal 35, thermal[:passive_radiator_ceiling_c]
    assert_operator thermal[:junction_headroom_k], :<, 0
    assert_operator thermal[:inlet_headroom_k], :>, 0
  end

  test "heat pump obeys Carnot cooling bound and includes work in the full energy budget" do
    r = result(radiator_temperature_c: 63, radiating_sides: 2, heat_pump_enabled: 1)
    thermal = r[:thermal]
    assert_equal true, thermal[:compatible]
    assert_equal true, thermal[:heat_pump_active]
    assert_in_delta 313.15, thermal[:evaporator_k], 1e-10
    assert_in_delta 341.15, thermal[:condenser_k], 1e-10
    assert_in_delta 3.914375, thermal[:cooling_cop], 1e-10
    assert_operator thermal[:cooling_cop], :<=, thermal[:carnot_cooling_cop]
    assert_in_delta 35_254.6703, r[:heat_pump_power_w], 0.001
    assert_in_delta 138_000 + r[:heat_pump_power_w], r[:load_w], 1e-8
    assert_equal r[:load_w], r[:heat_peak_w]
    assert_in_delta 132.94385, r[:radiator_sheet_area_m2], 0.001
    assert_in_delta r[:load_w] / 347.055, r[:solar_area_m2], 1e-8
  end

  test "heat pump is bypassed when passive transport works" do
    passive, enabled = result, result(heat_pump_enabled: 1)
    assert_equal false, enabled[:thermal][:heat_pump_active]
    assert_equal 0, enabled[:heat_pump_power_w]
    assert_equal passive[:solar_area_m2], enabled[:solar_area_m2]
    assert_equal passive[:radiator_sheet_area_m2], enabled[:radiator_sheet_area_m2]
  end

  test "heat pump and battery losses preserve orbit energy conservation" do
    r = result(radiator_temperature_c: 63, heat_pump_enabled: 1, sunlight_percent: 50,
      orbit_period_minutes: 60, battery_efficiency_percent: 81)
    generated_wh = r[:array_power_w] * 0.5
    rejected_wh = r[:heat_sun_w] * 0.5 + r[:heat_eclipse_w] * 0.5
    assert_in_delta generated_wh, rejected_wh, 1e-8
    assert_operator r[:battery_capacity_wh], :>, result(sunlight_percent: 50, orbit_period_minutes: 60, battery_efficiency_percent: 81)[:battery_capacity_wh]
  end

  test "radiator exposure scales exchange term and absorbed heat stays per physical face" do
    unobstructed = result
    partial = result(radiator_view_percent: 50)
    assert_in_delta unobstructed[:radiator_sheet_area_m2] * 2, partial[:radiator_sheet_area_m2], 1e-8
    heated = result(radiator_view_percent: 50, absorbed_flux_w_m2: 100)
    assert_in_delta unobstructed[:net_radiative_flux_w_m2] / 2 - 100, heated[:net_radiative_flux_w_m2], 1e-8
    assert_nil result(radiator_view_percent: 0)[:radiator_sheet_area_m2]
  end

  test "radiative temperature ratios use kelvin" do
    assert_in_delta 2.0592729, result(radiator_temperature_c: 90)[:net_radiative_flux_w_m2] / result(radiator_temperature_c: 30)[:net_radiative_flux_w_m2], 1e-7
  end

  test "environmental heat and a warmer sink increase radiator area" do
    assert_operator result(absorbed_flux_w_m2: 150)[:radiator_sheet_area_m2], :>, result[:radiator_sheet_area_m2]
    assert_operator result(sink_temperature_k: 250)[:radiator_sheet_area_m2], :>, result[:radiator_sheet_area_m2]
  end

  test "no finite radiator size when net rejection is zero or negative" do
    [result(radiator_temperature_c: 0, sink_temperature_k: 273.15), result(absorbed_flux_w_m2: 1500)].each do |r|
      assert_operator r[:net_radiative_flux_w_m2], :<=, 0
      assert_nil r[:radiator_sheet_area_m2]
      assert_nil r[:radiator_emitting_area_m2]
    end
  end

  test "areas and storage scale from rack to terawatt without changing flux" do
    rack = result(sunlight_percent: 62)
    terawatt = result(it_power_kw: 1e9, sunlight_percent: 62)
    ratio = 1e9 / 120
    %i[solar_area_m2 radiator_sheet_area_m2 battery_capacity_wh heat_peak_w].each do |key|
      assert_in_delta rack[key] * ratio, terawatt[key], terawatt[key] * 1e-12
    end
    assert_equal rack[:net_radiative_flux_w_m2], terawatt[:net_radiative_flux_w_m2]
  end

  test "inputs reject malformed nonfinite nested and out of range values" do
    [nil, "", "abc", "1kg", "NaN", "Infinity", "1e309", Float::NAN, Float::INFINITY, [], {}, -1, 0, 1e10].each do |value|
      calc = OrbitalPowerCalculator.new(it_power_kw: value)
      assert_not calc.valid?, "Accepted #{value.inspect}"
      assert calc.errors.key?(:it_power_kw)
      assert_raises(ArgumentError) { calc.calculate }
    end
    %i[overhead_factor sunlight_percent emissivity array_derating_percent battery_efficiency_percent battery_depth_percent].each do |key|
      assert_not OrbitalPowerCalculator.new(key => 0).valid?
    end
    assert_not OrbitalPowerCalculator.new(radiating_sides: 1.5).valid?
    assert_not OrbitalPowerCalculator.new(heat_pump_enabled: 0.5).valid?
    assert_not OrbitalPowerCalculator.new(radiator_view_percent: 1e-309).valid?
  end

  test "all parameter boundaries produce finite quantities or an explicit unsized radiator" do
    OrbitalPowerCalculator::INPUTS.each do |key, (_, minimum, maximum, _)|
      [minimum, maximum].each do |value|
        calc = OrbitalPowerCalculator.new(key => value)
        assert calc.valid?
        calc.calculate.each do |name, number|
          assert number.finite?, "#{key}=#{value} made #{name} nonfinite" if number.is_a?(Numeric)
          if number.is_a?(Hash)
            number.each { |nested, v| assert v.finite?, "#{key}=#{value} made #{nested} nonfinite" if v.is_a?(Numeric) }
          end
        end
      end
    end
  end
end
