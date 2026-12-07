# Run using development and RAILS_RELATIVE_URL_ROOT=/orbiting_datacenters.
# Exercises the live Rack mount, source assets, and scenario links without opening sockets.
require "rack/mock"
require "nokogiri"
require "uri"
mount = "/orbiting_datacenters"
raise "Set RAILS_RELATIVE_URL_ROOT=#{mount}" unless ENV["RAILS_RELATIVE_URL_ROOT"] == mount
raise "Live hosting must use development" unless Rails.env.development?
raise "Code reloading disabled" unless Rails.application.config.enable_reloading
raise "Templates cached" if ActionView::Base.cache_template_loading
raise "Detailed errors exposed" if Rails.application.config.consider_all_requests_local
raise "Web console exposed" if Rails.application.middleware.any? { |middleware| middleware.name == "WebConsole::Middleware" }
raise "Assets are not resolved from source" unless Rails.application.config.assets.resolve_with == [:environment]
app = Rack::Builder.parse_file(Rails.root.join("config.ru").to_s)
client = Rack::MockRequest.new(app)
request = ->(path) { client.get(path, "HTTP_HOST" => "www.unix.com", "HTTP_X_FORWARDED_PROTO" => "https") }
load_page = lambda do |href|
  url = URI.parse(href)
  unless url.relative? && url.host.nil? && url.path&.start_with?("#{mount}/")
    raise "Page link escapes the mount: #{href}"
  end

  response = request.call(href.split("#", 2).first)
  raise "Page returned #{response.status}: #{href}" unless response.status == 200

  document = Nokogiri::HTML(response.body)
  if url.fragment && !document.css("[id]").any? { |node| node["id"] == url.fragment }
    raise "Link fragment is missing from the destination: #{href}"
  end
  document
end
follow = lambda do |document, label, count: 1, fragment: nil|
  links = document.css("a[href]").select { |link| link.text.strip == label }
  raise "Expected #{count} link(s) labeled #{label.inspect}, found #{links.size}" unless links.size == count

  links.map do |link|
    href = link["href"]
    raise "#{label} lost its ##{fragment} fragment" if fragment && URI.parse(href).fragment != fragment

    load_page.call(href)
  end
end
field_value = ->(document, name) { Float(document.at_css("input##{name}")&.[]("value"), exception: false) }

page = load_page.call("#{mount}/")
raise "Form escapes the mount" unless page.at_css("form")["action"] == "#{mount}/"
assets = page.css("script[src], link[rel=stylesheet], link[rel=icon]").map { |node| node["src"] || node["href"] }
raise "Missing expected assets" unless assets.size == 3
assets.each do |path|
  raise "Asset escaped the mount: #{path}" unless path.start_with?("#{mount}/")
  asset = request.call(path)
  raise "Asset returned #{asset.status}: #{path}" unless asset.status == 200
end
page.css("a.chip").each do |link|
  raise "Preset escapes the mount" unless link["href"].start_with?("#{mount}/")
end

scenario_inputs = {it_power_kw: 1_000_000, radiating_sides: 2, sunlight_percent: 62, orbit_period_minutes: 110, launch_usd_kg: 1_234}
scenario = load_page.call("#{mount}/?#{scenario_inputs.to_query}")
two_sides = "select#radiating_sides option[value='2'][selected]"
raise "Query params lost" unless scenario.at_css("#results-title")&.text == "Your 1 GW IT scenario"
raise "Two-sided selection lost" unless scenario.at_css(two_sides)

fleet = follow.call(scenario, "Compare this scenario in Fleet Design").first
raise "Fleet target lost" unless fleet.at_css("#fleet-target")&.text&.squish == "Target fleet IT load 1 GW"
eclipse = follow.call(fleet, "Eclipse conditions").first
spacecraft = follow.call(eclipse, "Open Power & Heat", count: 2)
unless spacecraft.all? { |document| field_value.call(document, "it_power_kw") == 250 && document.at_css(two_sides) }
  raise "Spacecraft links lost per-vehicle capacity or radiator assumptions"
end
first_sunlight, second_sunlight = spacecraft.map { |document| field_value.call(document, "sunlight_percent") }
raise "Spacecraft links lost their derived sunlight" unless first_sunlight&.between?(63, 64) && second_sunlight == 100
unless spacecraft.all? { |document| field_value.call(document, "orbit_period_minutes")&.between?(96, 97) }
  raise "Spacecraft links lost their derived orbital period"
end

residence = follow.call(fleet, "Compare derelict residence", count: 2)
residence.zip(["4,000", "1,000"]).each do |document, expected_count|
  row = document.css("tbody tr").find { |candidate| candidate.at_css("th")&.text == "Active spacecraft" }
  raise "Derelict comparison lost its spacecraft count" unless row&.css("td")&.map(&:text) == [expected_count, expected_count]
end
restored_fleet = follow.call(residence.last, "Back to spacecraft comparison").first
raise "Derelict return lost the fleet target" unless restored_fleet.at_css("#fleet-target")&.text&.squish == "Target fleet IT load 1 GW"
farah = follow.call(residence.last, "Farah reference").first
raise "Linked scenario changed the Farah reference" unless farah.at_css("tbody")&.text&.include?("503,630 satellites")
debris = follow.call(farah, "Orbital Debris & Cascades methods", fragment: "model-title").first
raise "Debris methods link reached the wrong page" unless debris.at_css("h1")&.text&.include?("Orbital Debris & Cascades")

energy = follow.call(scenario, "Compare your IT load on the Energy Scale").first
energy_labels = energy.css(".energy-scale-label").map { |label| label.text.squish }
unless energy_labels.include?("Your selected IT load 1 GW") && energy_labels.include?("Orbital benchmark 1 TW")
  raise "Energy Scale lost the selected IT load or the fixed benchmark"
end
restored_scenario = follow.call(energy, "Back to your Power & Heat scenario", fragment: "results").first
%w[it_power_kw sunlight_percent orbit_period_minutes launch_usd_kg].each do |input|
  raise "Energy Scale return lost #{input}" unless field_value.call(restored_scenario, input) == scenario_inputs.fetch(input.to_sym)
end
raise "Energy Scale return lost the radiator assumptions" unless restored_scenario.at_css(two_sides)
terawatt = follow.call(energy, "Power & Heat calculation", fragment: "radiation-title").first
raise "Energy Scale cooling link lost the 1 TW baseline" unless terawatt.at_css("#results-title")&.text == "Your 1 TW IT scenario"

invalid = request.call("#{mount}/?it_power_kw=invalid")
raise "Invalid payload handling failed" unless invalid.status == 422
raise "Health check failed" unless request.call("#{mount}/up").status == 200
puts "Mounted development checks passed for reloading, error settings, forms, assets, health, and scenario links across Power & Heat, Fleet Design, Orbital Debris, and Energy Scale."
