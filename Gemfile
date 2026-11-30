source "https://rubygems.org"
ruby "3.2.2"
gem "rails", "~> 7.1.6"
gem "sprockets-rails"
gem "puma", ">= 5.0"
gem "tzinfo-data", platforms: %i[windows jruby]
group :development, :test do
  gem "debug", platforms: %i[mri windows]
end
group :test do
  # Rails 7.1's test runner uses the Minitest 5 API.
  gem "minitest", "~> 5.26"
end
