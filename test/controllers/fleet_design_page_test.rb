require "test_helper"

class FleetDesignPageTest < ActionDispatch::IntegrationTest
  test "calculator assumptions follow the fleet comparisons and return with each orbit" do
    get root_url, params: {it_power_kw: 2_500, solar_efficiency_percent: 37, radiator_temperature_c: 63,
      heat_pump_enabled: 1, radiating_sides: 2, sunlight_percent: 82, orbit_period_minutes: 110}
    assert_response :success
    fleet_link = link_for("Compare this scenario in Fleet Design")

    get fleet_link
    assert_response :success
    assert_select "#fleet-target", "Target fleet IT load 2.5 MW"
    assert_select "tbody tr", text: /Spacecraft needed\s*10\s*3/
    assert_select "tbody tr", text: /IT capacity per spacecraft\s*250 kW\s*1 MW/
    assert_select "tbody tr", text: /Installed fleet IT capacity\s*2.5 MW\s*3 MW/
    size_links = comparison_links("Open Power & Heat")
    assert_equal [250, 1_000], size_links.map { |href| Rack::Utils.parse_query(URI.parse(href).query).fetch("it_power_kw").to_f }

    get link_for("Eclipse conditions")
    assert_response :success
    assert_select "#fleet-target", "Target fleet IT load 2.5 MW"
    assert_select "tbody tr", text: /Sun angle above the orbital plane\s*0°\s*75°/
    assert_select "tbody tr", text: /Time in sunlight\s*\d+\.\d+ %\s*100 %/
    eclipse_links = comparison_links("Open Power & Heat")
    radiator_row = css_select("tbody tr").find { |row| row.at_css("th").text == "Radiator sheet area per spacecraft" }
    radiator_areas = radiator_row.css("td").map(&:text)
    assert_equal 2, eclipse_links.size
    eclipse_links.each_with_index do |href, index|
      query = Rack::Utils.parse_query(URI.parse(href).query)
      sunlight = query.fetch("sunlight_percent").to_f
      assert_operator query.fetch("orbit_period_minutes").to_f, :<, 110
      if index.zero?
        assert_operator sunlight, :<, 82
      else
        assert_equal 100, sunlight
      end

      get href
      assert_response :success
      assert_select "#results-title", "Your 250 kW IT scenario"
      assert_select "input#solar_efficiency_percent[value='37.0']"
      assert_select "input#radiator_temperature_c[value='63.0']"
      assert_select "select#radiating_sides option[value='2'][selected]"
      assert_select "select#heat_pump_enabled option[value='1'][selected]"
      assert_select "article.thermal .metric-value", radiator_areas.fetch(index)
    end
  end

  test "fleet comparison handles an environment with no finite radiator size" do
    get fleet_design_url, params: {radiator_view_percent: 0}
    assert_response :success
    assert_select "#fleet-target", "Target fleet IT load 1 GW"
    assert_select "tbody tr", text: /Fleet radiator sheet area\s*No finite size\s*No finite size/
  end

  test "invalid fleet assumptions show validation errors" do
    get fleet_design_url, params: {solar_efficiency_percent: {value: 35}, it_power_kw: 0}
    assert_response 422
    assert_select "[role=alert]", /IT power.*Solar cell efficiency/m
    assert_select "section[aria-labelledby='fleet-question'] table", count: 0
  end

  test "each spacecraft size carries its active population into the derelict comparison" do
    get fleet_design_url, params: {scenario: "farah"}
    reference_table = css_select("section[aria-labelledby='fleet-question'] tbody").first.text.squish

    get fleet_design_url, params: {it_power_kw: 250_000, solar_efficiency_percent: 37}
    assert_response :success
    derelict_links = comparison_links("Compare derelict residence")
    assert_equal 2, derelict_links.size

    derelict_links.zip([["Smaller spacecraft", "1,000", 4, 40], ["Larger spacecraft", "250", 1, 10]]).each do |href, (label, count, shorter, longer)|
      get href
      assert_response :success
      assert_select "#derelict-source", /#{label}/
      assert_select "#derelict-shell", /946–1,002 km.*600 km/m
      assert_select "tbody tr", text: /Active spacecraft\s*#{count}\s*#{count}/
      assert_select "tbody tr", text: /Fleet replacement interval\s*5 yr\s*5 yr/
      assert_select "tbody tr", text: /Disposal failure probability\s*1 %\s*1 %/
      assert_select "tbody tr", text: /Mean derelict residence\s*2 yr\s*20 yr/
      assert_select "tbody tr", text: /Failed targets in the shell\s*#{shorter} satellites\s*#{longer} satellites/
    end

    get link_for("Back to spacecraft comparison")
    assert_response :success
    assert_select "#fleet-target", "Target fleet IT load 250 MW"
    get derelict_links.last
    get link_for("Farah reference")
    assert_response :success
    assert_select "section[aria-labelledby='fleet-question'] tbody", reference_table
  end

  test "standalone derelict comparison uses the worked population and unknown cases return 404" do
    get fleet_design_url, params: {scenario: "derelict-residence"}
    assert_response :success
    assert_select "tbody tr", text: /Active spacecraft\s*4,000\s*4,000/

    get fleet_design_url, params: {scenario: "derelict-residence", source_scenario: "spacecraft-size", source_case: "unknown"}
    assert_response :not_found
  end

  test "an eclipse case carries a small population and displays its nonzero exposure" do
    get fleet_design_url, params: {scenario: "eclipse", it_power_kw: 120}
    assert_response :success
    derelict_links = comparison_links("Compare derelict residence")
    assert_equal 2, derelict_links.size

    get derelict_links.last
    assert_response :success
    assert_select "#derelict-source", /Sun high above the plane/
    assert_select "tbody tr", text: /Active spacecraft\s*1\s*1/
    first_hit = css_select("tbody tr").find { |row| row.at_css("th").text == "First-hit R₀" }.css("td").map { |cell| Float(cell.text) }
    assert_operator first_hit.first, :>, 0
    assert_operator first_hit.last, :>, first_hit.first
  end

  private

  def comparison_links(label)
    css_select("section[aria-labelledby='fleet-question'] table a").filter_map do |link|
      link["href"] if link.text == label
    end
  end

  def link_for(label)
    link = css_select("a").find { |candidate| candidate.text.strip == label }
    assert link, "Missing link: #{label}"
    link["href"]
  end
end
