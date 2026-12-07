require "test_helper"

class ScenariosControllerTest < ActionDispatch::IntegrationTest
  test "default page renders the calculator sources and comparison table" do
    get root_url
    assert_response :success
    assert_select "h1", /Orbiting Datacenters/
    assert_select "form[method=get]"
    assert_select "input#it_power_kw[value='120']"
    assert_select "#results"
    assert_select "#temperature-explorer"
    assert_select "a[href*='nasa.gov']", minimum: 1
    assert_select "#engineering-mass table", 1
    assert_select "#lifecycle-economics table", 1
    assert_select "script[src*='explorer']"
  end

  test "preset query changes power scale and retains assumptions" do
    get root_url, params: {it_power_kw: 1_000_000_000, sunlight_percent: 62, emissivity: 0.8}
    assert_response :success
    assert_select "#results-title", "Your 1 TW IT scenario"
    assert_select "input#sunlight_percent[value='62']"
    assert_select "input#emissivity[value='0.8']"
    assert_match "Nominal battery capacity", response.body
  end

  test "calculator input labels show names and units alongside separate help text" do
    get root_url
    assert_response :success
    assert_select "label[for='panel_kg_m2']", "Solar array mass (kg/m²)"
    assert_select "input#panel_kg_m2[aria-describedby='panel_kg_m2_hint']"
    assert_select "#panel_kg_m2_hint", /Active array assembly mass per m²/
    assert_select "label[for='gpu_junction_limit_c']", "GPU junction ceiling (°C)"
    assert_select "input#gpu_junction_limit_c[aria-describedby='gpu_junction_limit_c_hint']"
    assert_select "#gpu_junction_limit_c_hint", /Illustrative hardware ceiling/
    assert_select "label[for='it_power_kw']", "IT power (kW)"
    assert_select "input#it_power_kw[aria-describedby='it_power_kw_hint']"
    assert_select "#it_power_kw_hint", /IT load only/
  end

  test "energy scale links open the terawatt calculator scenario" do
    get energy_scale_url
    assert_response :success

    calculator_path = root_path(it_power_kw: 1_000_000_000)
    assert_select "a", text: "Power & Heat calculation", count: 1 do |links|
      assert_equal "#{calculator_path}#radiation-title", links.first["href"]
    end
    assert_select "a", text: "Explore solar collection and cooling at 1 TW", count: 1 do |links|
      assert_equal calculator_path, links.first["href"]
    end

    get calculator_path
    assert_response :success
    assert_select "#results-title", "Your 1 TW IT scenario"
    assert_select "#radiation-title", /Cooling is a surface-area problem/
  end

  test "energy scale compares the selected load and returns its calculator assumptions" do
    get root_url, params: {it_power_kw: 125, sunlight_percent: 62, radiator_temperature_c: 37.5, launch_usd_kg: 1234}
    assert_response :success
    energy_link = css_select("a").find { |link| link.text == "Compare your IT load on the Energy Scale" }
    assert energy_link

    get energy_link["href"]
    assert_response :success
    assert_select ".energy-scale-bars li", text: /Your selected IT load\s+125 kW/, count: 1 do |rows|
      meter = rows.first.at_css("meter")
      value = Float(meter["value"])
      assert_in_delta Math.log10(125_000), value, 1e-12
      assert_operator value, :>, Float(meter["min"])
    end
    assert_select ".energy-scale-bars li", text: /Orbital benchmark\s+1 TW/, count: 1

    return_link = css_select("a").find { |link| link.text == "Back to your Power & Heat scenario" }
    assert return_link
    assert_equal "results", URI.parse(return_link["href"]).fragment
    get return_link["href"]
    assert_response :success
    assert_select "#results-title", "Your 125 kW IT scenario"
    assert_select "input#sunlight_percent[value='62.0']"
    assert_select "input#radiator_temperature_c[value='37.5']"
    assert_select "input#launch_usd_kg[value='1234.0']"
  end

  test "energy scale fits the smallest supported load and annotates the matching terawatt benchmark" do
    get energy_scale_url, params: {it_power_kw: 1}
    assert_response :success
    assert_select ".energy-scale-bars li", text: /Your selected IT load\s+1 kW/ do |rows|
      meter = rows.first.at_css("meter")
      assert_operator Float(meter["min"]), :<, 3
      assert_equal 3, Float(meter["value"])
    end

    get energy_scale_url, params: {it_power_kw: 1_000_000_000}
    assert_response :success
    assert_select ".energy-scale-bars li", count: 4
    assert_select ".energy-scale-bars li", text: /Orbital benchmark\s+1 TW.*matches your scenario/m
  end

  test "energy scale validates shared calculator assumptions before plotting a custom load" do
    get energy_scale_url, params: {it_power_kw: {value: 125}, launch_usd_kg: -1}
    assert_response 422
    assert_select "[role=alert]", /IT power.*Launch delivery cost/m
    assert_select ".energy-scale-bars li", count: 4
    assert_select "a", text: "Back to your Power & Heat scenario", count: 0
  end

  test "invalid inputs show errors without rendering stale results" do
    ["0", "-1", "oops", "1e309", ["120"], {value: "120"}].each do |value|
      get root_url, params: {it_power_kw: value}
      assert_response 422
      assert_select "[role=alert]", /Please correct/
      assert_select "input#it_power_kw[aria-invalid=true]"
      assert_select "#results", 0
    end
  end

  test "unphysical radiator environment returns an explanatory result" do
    get root_url, params: {absorbed_flux_w_m2: 1500}
    assert_response :success
    assert_select "[role=status]", /No finite radiator size/
    assert_no_match /NaN|Infinity/, response.body
    assert_select "#lifecycle-economics", 0
    assert_select "#engineering-results", /Correct the thermal scenario first/
    preview = JSON.parse(css_select("#temperature-explorer").first["data-previews"]).fetch("40")
    assert_nil preview.fetch("sheet_area")
    assert_operator preview.fetch("flux"), :<, 0
    assert_equal 220, preview.fetch("point").last
  end

  test "mission assumptions validate and persist across scenario presets" do
    get root_url, params: {launch_usd_kg: 1234, reserve_minutes: 30}
    assert_response :success
    assert_select "input#launch_usd_kg[value='1234']"
    assert_select "input#reserve_minutes[value='30']"
    assert_select "a.chip[href*='launch_usd_kg=1234.0']", minimum: 1
    get root_url, params: {launch_usd_kg: "1e309"}
    assert_response 422
    assert_select "input#launch_usd_kg[aria-invalid=true]"
    assert_select "#results", 0
    get root_url, params: {failure_hazard_percent: {value: 5}}
    assert_response 422
  end

  test "thermal incompatibility and heat pump changes are visible through the full form" do
    get root_url, params: {radiator_temperature_c: 63, radiating_sides: 2}
    assert_response :success
    assert_select "#thermal-budget [role=status]", /passive temperature path exceeds/
    assert_select "#lifecycle-economics", 0
    get root_url, params: {radiator_temperature_c: 63, radiating_sides: 2, heat_pump_enabled: 1, radiator_view_percent: 50}
    assert_response :success
    assert_select "#thermal-budget [role=status]", /Heat-pump scenario active/
    assert_select "select#heat_pump_enabled option[value='1'][selected]"
    assert_select "#lifecycle-economics", 1
    assert_select "a.chip[href*='heat_pump_enabled=1.0']", minimum: 1
    get root_url, params: {heat_pump_enabled: 0.5}
    assert_response 422
    assert_select "select#heat_pump_enabled[aria-invalid=true]"
  end

  test "temperature explorer uses Rails results for each whole-degree preview and the comparison table" do
    assumptions = {radiator_temperature_c: 63.5, radiating_sides: 2, heat_pump_enabled: 1,
      radiator_view_percent: 50, sunlight_percent: 62}
    get root_url, params: assumptions
    assert_response :success
    previews = JSON.parse(css_select("#temperature-explorer").first["data-previews"])
    assert_equal (0..120).map(&:to_s), previews.keys
    [0, 40, 63, 64, 120].each do |temperature|
      result = OrbitalPowerCalculator.new(assumptions.merge(radiator_temperature_c: temperature)).calculate
      preview = previews.fetch(temperature.to_s)
      assert_in_delta result.fetch(:net_radiative_flux_w_m2), preview.fetch("flux"), 1e-9
      assert_in_delta result.fetch(:radiator_sheet_area_m2), preview.fetch("sheet_area"), 1e-9
      if result.fetch(:thermal).fetch(:heat_pump_active)
        assert_equal result.fetch(:heat_pump_power_w) / 1000, preview.fetch("compressor_kw")
      else
        assert_nil preview.fetch("compressor_kw")
      end
      assert_equal result.fetch(:thermal).fetch(:passive_compatible), preview.fetch("passive_compatible")
    end

    assert_select "input#radiator_temperature_c[value='63.5']"
    assert_select "input#explorer-temperature[value='64']"
    assert_select "#explorer-temperature-label", "64°C"
    assert_select "#curve-marker" do |nodes|
      assert_equal previews.fetch("64").fetch("point"), %w[cx cy].map { |axis| Float(nodes.first[axis]) }
    end
    assert_select "table tbody tr", text: /63°C.*Heat pump \(assumed\)/m
  end

  test "header credits the originating video and Joseph Farah's own profile" do
    get root_url
    assert_response :success
    assert_select "header a[href='https://josephfarah.co/']", "Dr. Joseph Farah"
    assert_select "header a[href='https://www.youtube.com/watch?v=S1umCJfbJ0w']"
    assert_select "header", /Las Cumbres Observatory and UC Santa Barbara/
  end

  test "two sided radiator selection survives rendering and preset links" do
    get root_url, params: {radiating_sides: 2}
    assert_response :success
    assert_select "select#radiating_sides option[value='2'][selected]"
    assert_select "a[href*='radiating_sides=2']", minimum: 1
  end

  test "explorer script and stylesheet are served by the asset pipeline" do
    get root_url
    script = css_select("script[src*='explorer']").first["src"]
    stylesheet = css_select("link[rel=stylesheet]").first["href"]
    get script
    assert_response :success
    assert_match "requestSubmit", response.body
    get stylesheet
    assert_response :success
    assert_match "--primary", response.body
  end

  test "query values are escaped" do
    get root_url, params: {it_power_kw: '<script>alert(1)</script>'}
    assert_response 422
    assert_no_match '<script>alert(1)</script>', response.body
  end

  test "health route is available and unknown routes are not silently successful" do
    get rails_health_check_url
    assert_response :success
    get '/not-a-real-route'
    assert_response :not_found
  end
end
