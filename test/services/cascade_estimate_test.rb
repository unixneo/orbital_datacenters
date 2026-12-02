require "test_helper"

class CascadeEstimateTest < ActiveSupport::TestCase
  setup do
    @upper, @region = CascadeEstimate.scenarios
  end

  test "SI exposure matches an independent calculation in kilometers" do
    assert_equal 31_557_600, CascadeEstimate::SECONDS_PER_YEAR
    assert_in_delta 88.378208708, @upper[:inputs][:lifetime_years], 1e-9

    [
      [@upper, 7_317, 7_373, 5_036.3, 88.378208708, 3.79648327762664e10],
      [@region, 6_971, 7_471, 8_000, 100, 3.27623132445801e11]
    ].each do |result, inner_km, outer_km, failed_count, years, thin_km3|
      exact_km3 = 4 * Math::PI / 3 * (outer_km**3 - inner_km**3)
      assert_in_delta exact_km3, result[:volume_m3] / 1e9, 0.001
      assert_in_delta thin_km3, result[:thin_volume_m3] / 1e9, 0.001
      assert_operator result[:thin_volume_m3], :<, result[:volume_m3]
      assert_in_delta failed_count / exact_km3, result[:density_m3] * 1e9, 1e-16
      relative_distance_km = 10 * years * 31_557_600
      assert_in_delta relative_distance_km, result[:relative_distance_m] / 1_000, 0.1
      expected_exposure = failed_count / exact_km3 * 0.0004 * relative_distance_km
      assert_in_delta expected_exposure, result[:exposure], 1e-10
    end
  end

  test "central scenarios and all sensitivity cases match independently computed values" do
    assert_in_delta 147.991628869, @upper[:linear], 1e-8
    assert_in_delta 77.234325497, @upper[:first_hit], 1e-8
    expected = {
      central: [30.811007676, 26.516557463],
      area_m2: [7.702751919, 7.413562578],
      lifetime_years: [7.394641842, 7.127854513],
      fragment_yield: [9.243302303, 7.954967239],
      relative_speed_m_s: [23.108255757, 20.632606046],
      failed_fraction: [15.405503838, 14.277516055],
      combined: [0.207974302, 0.207255076],
      long_lifetime: [92.433023027, 60.320290722]
    }
    rows = CascadeEstimate.sensitivity(@region).to_h
    assert_equal expected.keys, rows.keys
    expected.each do |key, (linear, first_hit)|
      assert_in_delta linear, rows.fetch(key)[:linear], 1e-8, key.to_s
      assert_in_delta first_hit, rows.fetch(key)[:first_hit], 1e-8, key.to_s
    end
  end

  test "zero exposure gives zero offspring and first-hit probability saturates" do
    result = CascadeEstimate.calculate(**@region[:inputs].merge(failed_fraction: 0))
    assert_equal [0, 0, 0, 0], result.values_at(:exposure, :probability, :linear, :first_hit)
    tiny = 1e-18
    assert_in_delta tiny, CascadeEstimate.first_hit_probability(tiny), 1e-32
    large = CascadeEstimate.calculate(**@region[:inputs].merge(lifetime_years: 1e8))
    assert_equal 1, large[:probability]
    assert_equal @region[:inputs][:fragment_yield], large[:first_hit]
    assert_operator large[:linear], :>, large[:first_hit]
  end

  test "offspring counts increase with either exposure inputs or fragment yield" do
    inputs = @region.fetch(:inputs)
    %i[failed_fraction area_m2 relative_speed_m_s lifetime_years fragment_yield].each do |key|
      result = CascadeEstimate.calculate(**inputs.merge(key => inputs.fetch(key) * 2))
      assert_in_delta @region[:linear] * 2, result[:linear], 1e-12
      assert_operator result[:first_hit], :>, @region[:first_hit]
      assert_operator result[:first_hit], :<=, result[:linear]
    end
  end

  test "changing one input to its threshold yields unity for each model" do
    [@upper, @region].each do |scenario|
      inputs = scenario.fetch(:inputs)
      CascadeEstimate.thresholds(scenario).each do |model, values|
        variants = [
          {failed_fraction: values[:failed_satellites] / inputs[:satellites]},
          {lifetime_years: values[:lifetime_years]},
          {area_m2: values[:area_m2]}
        ]
        variants.each do |change|
          assert_in_delta 1, CascadeEstimate.calculate(**inputs.merge(change))[model], 1e-12
        end
      end
    end

    thresholds = CascadeEstimate.thresholds(@region)
    assert_in_delta 259.647463796, thresholds[:linear][:failed_satellites], 1e-8
    assert_in_delta 3.261930268, thresholds[:first_hit][:lifetime_years], 1e-8
    assert_in_delta 13.047721073, thresholds[:first_hit][:area_m2], 1e-8
    single_fragment = CascadeEstimate.calculate(**@region[:inputs].merge(fragment_yield: 1))
    assert_equal [:linear], CascadeEstimate.thresholds(single_fragment).keys
  end
end
