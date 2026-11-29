# frozen_string_literal: true

source 'https://rubygems.org'

# TEMPORARY: triangulum (<= 0.41.0) declares `tucana ~> 0.0`, but it only forwards protobuf bytes to its bundled
# validator, which reads tucana 1.x messages unchanged (1.x only added the file protos). Relax that single
# requirement until a triangulum release accepts tucana 1.x; remove this block together with that bump.
module RelaxTriangulumTucanaRequirement
  def dependencies
    deps = super
    return deps unless name == 'triangulum'

    # mutated in place: Bundler keeps references to this array
    deps.each_with_index do |dep, index|
      next unless dep.name == 'tucana' && dep.requirement.to_s.include?('~>')

      deps[index] = Gem::Dependency.new('tucana', '>= 0.0.82', dep.type)
    end
  end
end
[Gem::Specification, Bundler::EndpointSpecification, Bundler::RemoteSpecification]
  .each { |klass| klass.prepend(RelaxTriangulumTucanaRequirement) }

ruby '3.4.13'

# Bundle edge Rails instead: gem "rails", github: "rails/rails", branch: "main"
gem 'rails', '~> 8.1.0'

# Use postgresql as the database for Active Record
gem 'pg', '~> 1.1'

# Use the Puma web server [https://github.com/puma/puma]
gem 'puma', '>= 5.0'

# Use Redis adapter to run Action Cable in production
# gem "redis", ">= 4.0.1"

# Use Kredis to get higher-level data types in Redis [https://github.com/rails/kredis]
# gem "kredis"

# Use Active Model has_secure_password [https://guides.rubyonrails.org/active_model_basics.html#securepassword]
gem 'bcrypt', '~> 3.1.7'

# Windows does not include zoneinfo files, so bundle the tzinfo-data gem
gem 'tzinfo-data', platforms: %i[windows jruby]

# Reduces boot times through caching; required in config/boot.rb
gem 'bootsnap', require: false

# Use Active Storage variants [https://guides.rubyonrails.org/active_storage_overview.html#transforming-images]
# gem "image_processing", "~> 1.2"

# Use Rack CORS for handling Cross-Origin Resource Sharing (CORS), making cross-origin Ajax possible
# gem "rack-cors"

group :development, :test do
  # See https://guides.rubyonrails.org/debugging_rails_applications.html#debugging-with-the-debug-gem
  gem 'debug', platforms: %i[mri windows]

  gem 'rspec-rails', '~> 8.0'

  gem 'factory_bot_rails', '~> 6.2'
  gem 'test-prof', '~> 1.0'

  gem 'shoulda-matchers', '~> 8.0'

  gem 'rspec_junit_formatter', '~> 0.8.0', require: false
  gem 'rspec-parameterized', '~> 2.0'

  gem 'database_cleaner-active_record', '~> 2.1'

  gem 'simplecov', '~> 1.3.0', require: false
  gem 'simplecov-cobertura', '~> 4.0', require: false
end

group :development do
  gem 'rubocop-factory_bot', '~> 2.23', require: false
  gem 'rubocop-graphql', '~> 1.3', require: false
  gem 'rubocop-rails', '~> 2.19', require: false
  gem 'rubocop-rspec', '~> 3.0', require: false
  gem 'rubocop-rspec_rails', '~> 2.30', require: false
  # Speed up commands on slow machines / big apps [https://github.com/rails/spring]
  # gem "spring"
end

gem 'graphql', '~> 2.1'

gem 'seed-fu', '~> 2.3'

gem 'lograge', '~> 0.15.0'

gem 'declarative_policy', '~> 2.0'

gem 'code0-license', '~> 0.4.0'

gem 'good_job', '~> 4.0'

gem 'rotp'

gem 'grpc', '~> 1.67'
gem 'tucana', '1.1.0'

gem 'code0-identities', '~> 0.0.6'

gem 'pry', '~> 0.16.0'
gem 'pry-byebug', '~> 3.10'

gem 'code0-zero_track', '0.1.0', require: %w[code0/zero_track/features/database_partitioning]

gem 'image_processing', '>= 1.2'

# ActiveStorage S3 service (rails.file_storage.service: s3), loaded by ActiveStorage on demand
gem 'aws-sdk-s3', '~> 1.0', require: false

gem 'json-schema', '~> 6.0'

gem 'triangulum', '0.41.0'

gem 'benchmark'

# OpenTelemetry
gem 'opentelemetry-exporter-otlp', '~> 0.37.0' # we need this to get traces
gem 'opentelemetry-exporter-otlp-logs', '~> 0.7.0' # we need this to get logs
gem 'opentelemetry-exporter-otlp-metrics', '~> 0.15.0' # we need this to get metrics
gem 'opentelemetry-instrumentation-all', '~> 0.102.0' # we need this for logs and traces
gem 'opentelemetry-instrumentation-logger', '~> 0.5.0' # we need this to get logs
