# Run using development and RAILS_RELATIVE_URL_ROOT=/orbiting_datacenters.
# Exercises the actual live Rack mount and source assets without opening sockets.
require "rack/mock"
require "nokogiri"
raise "Set RAILS_RELATIVE_URL_ROOT=/orbiting_datacenters" unless ENV["RAILS_RELATIVE_URL_ROOT"] == "/orbiting_datacenters"
raise "Live hosting must use development" unless Rails.env.development?
raise "Code reloading disabled" unless Rails.application.config.enable_reloading
raise "Templates cached" if ActionView::Base.cache_template_loading
raise "Detailed errors exposed" if Rails.application.config.consider_all_requests_local
raise "Web console exposed" if Rails.application.middleware.any? { |middleware| middleware.name == "WebConsole::Middleware" }
raise "Assets are not resolved from source" unless Rails.application.config.assets.resolve_with == [:environment]
app = Rack::Builder.parse_file(Rails.root.join("config.ru").to_s)
client = Rack::MockRequest.new(app)
request = ->(path) { client.get(path, "HTTP_HOST" => "www.unix.com", "HTTP_X_FORWARDED_PROTO" => "https") }
response = request.call("/orbiting_datacenters/")
raise "Page returned #{response.status}" unless response.status == 200
page = Nokogiri::HTML(response.body)
raise "Form escapes the mount" unless page.at_css("form")["action"] == "/orbiting_datacenters/"
assets = page.css("script[src], link[rel=stylesheet], link[rel=icon]").map { |node| node["src"] || node["href"] }
raise "Missing expected assets" unless assets.size == 3
assets.each do |path|
  raise "Asset escaped the mount: #{path}" unless path.start_with?("/orbiting_datacenters/")
  asset = request.call(path)
  raise "Asset returned #{asset.status}: #{path}" unless asset.status == 200
end
page.css("a.chip").each do |link|
  raise "Preset escapes the mount" unless link["href"].start_with?("/orbiting_datacenters/")
end
scenario = request.call("/orbiting_datacenters/?it_power_kw=1000000&radiating_sides=2&sunlight_percent=62")
raise "Query params lost" unless scenario.status == 200 && scenario.body.include?("Your 1 GW IT scenario")
raise "Two-sided selection lost" unless Nokogiri::HTML(scenario.body).at_css("option[value='2'][selected]")
invalid = request.call("/orbiting_datacenters/?it_power_kw=invalid")
raise "Invalid payload handling failed" unless invalid.status == 422
raise "Health check failed" unless request.call("/orbiting_datacenters/up").status == 200
puts "Mounted live development app passed: reloading, error settings, page, form, presets, queries, validation, health, CSS, JS, favicon."
