# Local development plus the existing unix.com reverse proxy, when configured.
Rails.application.config.hosts += ["unix.com", "www.unix.com"] unless Rails.env.test?
