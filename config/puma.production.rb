# Compatibility for the initially installed systemd unit. Live hosting now
# intentionally uses development mode; future unit installs use puma.live.rb.
live_config = File.expand_path("puma.live.rb", __dir__)
# Puma's `load` DSL queues another file after the initial file list was read.
# Evaluate here so the installed compatibility entrypoint applies its settings.
instance_eval(File.read(live_config), live_config, 1)
