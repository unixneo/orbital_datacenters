# Project preferences

- The user explicitly wants this application to always run in Rails development mode, including the live www.unix.com/orbiting_datacenters deployment. Preserve automatic code/template reloading; do not switch hosting back to production mode without an explicit user request.
- Live hosting uses config/puma.live.rb. config/puma.production.rb is only a compatibility entrypoint for the originally installed service and loads that same development configuration.
- The legacy .env.production filename is retained for installed services; its RAILS_ENV must be development. Never print or commit its secret contents.
- Keep detailed exception pages and interactive web consoles disabled on the public app. Resolve assets from source rather than stale precompiled manifests.
