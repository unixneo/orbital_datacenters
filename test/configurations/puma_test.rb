require "test_helper"
require "puma/configuration"

class PumaTest < ActiveSupport::TestCase
  test "both current and installed compatibility configs bind the intended live port" do
    %w[puma.live.rb puma.production.rb].each do |filename|
      config = Puma::Configuration.new(config_files: [Rails.root.join("config", filename).to_s])
      config.load
      config.clamp
      assert_equal ["tcp://127.0.0.1:3003"], config.options[:binds], filename
      assert_equal "development", config.options[:environment], filename
      assert_equal 2, config.options[:min_threads], filename
      assert_equal 5, config.options[:max_threads], filename
    end
  end
end
