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
    assert_select "#temperature-explorer[data-view-percent='50.0'][data-pump-enabled='1.0']"
    assert_select "#lifecycle-economics", 1
    assert_select "a.chip[href*='heat_pump_enabled=1.0']", minimum: 1
    get root_url, params: {heat_pump_enabled: 0.5}
    assert_response 422
    assert_select "select#heat_pump_enabled[aria-invalid=true]"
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
