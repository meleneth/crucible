FROM ruby:4.0.10-trixie
RUN apt-get update -qq && apt-get install -y --no-install-recommends git ca-certificates && rm -rf /var/lib/apt/lists/*
RUN groupadd --gid 1000 overlay && useradd --uid 1000 --gid 1000 --no-create-home overlay \
    && mkdir -p /run/crucible-overlay && touch /run/crucible-overlay/.keep && chown -R 1000:1000 /run/crucible-overlay
WORKDIR /builder
COPY backend/overlay_builder/ ./
USER 1000:1000
ENV HOME=/tmp
ENTRYPOINT ["ruby", "/builder/server.rb"]
