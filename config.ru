# This file is used by Rack-based servers to start the application.

require_relative "config/environment"

mount_path = ENV.fetch("RAILS_RELATIVE_URL_ROOT", "/")
map(mount_path.empty? ? "/" : mount_path) { run Rails.application }
Rails.application.load_server
