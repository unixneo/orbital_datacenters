# The hosted app always runs in development mode, as requested by its owner.
# Apache terminates TLS; Puma only accepts connections from the local host.
directory File.expand_path("..", __dir__)
environment "development"
bind "tcp://127.0.0.1:3003"
threads 2, 5
workers 0
pidfile "tmp/pids/puma-live.pid"
