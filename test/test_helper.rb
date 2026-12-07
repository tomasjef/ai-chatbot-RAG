ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"

module ActiveSupport
  class TestCase
    # Run tests in parallel with specified workers
    parallelize(workers: :number_of_processors)

    # Setup all fixtures in test/fixtures/*.yml for all tests in alphabetical order.
    fixtures :all

    # Rate limit counters live in the cache, so each test starts from zero
    setup { Rails.cache.clear }
  end
end

# Tests stub OpenAI. If one forgets to, the call fails on an unresolvable
# host instead of reaching the real API with a developer's key.
OpenAI.configure { |config| config.uri_base = "https://openai.invalid/" }
