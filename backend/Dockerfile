# syntax=docker/dockerfile:1
# check=error=true

# This Dockerfile is designed for production, not development. Use with Kamal or build'n'run by hand:
# docker build -t backend .
# docker run -d -p 80:80 -e RAILS_MASTER_KEY=<value from config/master.key> --name backend backend

# For a containerized dev environment, see Dev Containers: https://guides.rubyonrails.org/getting_started_with_devcontainer.html

# Make sure RUBY_VERSION matches the Ruby version in .ruby-version
ARG RUBY_VERSION=4.0.10
# Only these resolved versions affect the compiler cache across app dependency edits.
FROM ruby:${RUBY_VERSION}-trixie AS wasm-versions
WORKDIR /versions
COPY backend/.ruby-version backend/Gemfile backend/Gemfile.lock ./
COPY backend/frontend/package.json backend/frontend/runtime_versions.rb ./frontend/
RUN ruby frontend/runtime_versions.rb > /runtime-versions

FROM ruby:${RUBY_VERSION}-trixie AS wasm-build
WORKDIR /wasm
RUN apt-get update -qq && apt-get install --no-install-recommends -y \
    build-essential git curl ca-certificates autoconf bison cmake pkg-config python3 libyaml-dev libssl-dev \
    && rm -rf /var/lib/apt/lists/*
COPY backend/frontend/build-runtime ./frontend/
COPY --from=wasm-versions /runtime-versions ./
RUN mkdir -p /opt/crucible && bash frontend/build-runtime /opt/crucible/ruby.wasm runtime-versions

FROM ruby:${RUBY_VERSION}-trixie AS base

# Rails app lives here
WORKDIR /rails

# Install base packages
RUN apt-get update -qq && \
    apt-get install --no-install-recommends -y curl libjemalloc2 libvips postgresql-client && \
    ln -s /usr/lib/$(uname -m)-linux-gnu/libjemalloc.so.2 /usr/local/lib/libjemalloc.so && \
    rm -rf /var/lib/apt/lists /var/cache/apt/archives

# Set production environment variables and enable jemalloc for reduced memory usage and latency.
ENV RAILS_ENV="production" \
    BUNDLE_DEPLOYMENT="1" \
    BUNDLE_PATH="/usr/local/bundle" \
    BUNDLE_WITHOUT="development" \
    LD_PRELOAD="/usr/local/lib/libjemalloc.so"

# Throw-away build stage to reduce size of final image
FROM base AS build

# Install packages needed to build gems
RUN apt-get update -qq && \
    apt-get install --no-install-recommends -y build-essential git nodejs npm libpq-dev libvips libyaml-dev pkg-config libpq-dev && \
    rm -rf /var/lib/apt/lists /var/cache/apt/archives

# Install application gems
COPY backend/vendor/* ./vendor/
RUN mkdir -p "${BUNDLE_PATH}" && chmod -R 777 "${BUNDLE_PATH}"
COPY gems/crucible /gems/crucible
COPY gems/crucible-charts /gems/crucible-charts
COPY backend/Gemfile backend/Gemfile.lock ./

RUN bundle install && \
    rm -rf ~/.bundle/ "${BUNDLE_PATH}"/ruby/*/cache "${BUNDLE_PATH}"/ruby/*/bundler/gems/*/.git && \
    # -j 1 disable parallel compilation to avoid a QEMU bug: https://github.com/rails/bootsnap/issues/495
    bundle exec bootsnap precompile -j 1 --gemfile

# Copy application code
COPY --from=wasm-build /opt/crucible/ruby.wasm /opt/crucible/ruby.wasm
COPY backend/ .
RUN bash frontend/build && rm -rf frontend/node_modules

# Precompile bootsnap code for faster boot times.
# -j 1 disable parallel compilation to avoid a QEMU bug: https://github.com/rails/bootsnap/issues/495
RUN bundle exec bootsnap precompile -j 1 app/ lib/

# Precompiling assets for production without requiring secret RAILS_MASTER_KEY
RUN SECRET_KEY_BASE_DUMMY=1 ./bin/rails assets:precompile




# Final stage for app image
FROM base

RUN apt-get update -qq && \
  apt-get install --no-install-recommends -y libpq5 && \
  rm -rf /var/lib/apt/lists /var/cache/apt/archives
# Run and own only the runtime files as a non-root user for security
RUN groupadd --system --gid 1000 rails && \
    useradd rails --uid 1000 --gid 1000 --create-home --shell /bin/bash
USER 1000:1000

# Copy built artifacts: gems, application
COPY --chown=rails:rails --from=build "${BUNDLE_PATH}" "${BUNDLE_PATH}"
COPY --from=build /gems/crucible /gems/crucible
COPY --from=build /gems/crucible-charts /gems/crucible-charts
COPY --chown=rails:rails --from=build /rails /rails

# Entrypoint prepares the database.
ENTRYPOINT ["/rails/bin/docker-entrypoint"]

# Start server via Thruster by default, this can be overwritten at runtime
EXPOSE 80
CMD ["./bin/thrust", "./bin/rails", "server"]
LABEL org.opencontainers.image.vendor="Mobilis"
LABEL mobilis.project="crucible"
LABEL mobilis.service="backend"
