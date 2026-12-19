#!/usr/bin/env ruby
# frozen_string_literal: true

require "mobilis"

Mobilis::DSL.generate("crucible") do
  database = postgres("postgres")
  cache = redis("redis")

  backend = rails("backend", primary_database: database) do |svc|
    svc.use_rspec!
    svc.use_haml!
    svc.use_tailwind!
    svc.use_uuid_primary_keys!
    svc.add_gem("redis")
    svc.env_var_alias("REDIS_URL", "redis_redis_url")
    svc.local_gem("crucible", path: "../gems/crucible")
    svc.local_gem("crucible-charts", path: "../gems/crucible-charts",
                  require_name: "crucible/charts")
  end

  connect(from: backend, to: cache)
end
