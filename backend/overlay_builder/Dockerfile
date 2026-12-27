FROM ruby:4.0.10-trixie
RUN apt-get update -qq && apt-get install -y --no-install-recommends git ca-certificates && rm -rf /var/lib/apt/lists/*
RUN groupadd --gid 1000 overlay && useradd --uid 1000 --gid 1000 --no-create-home overlay \
    && mkdir -p /run/crucible-overlay && touch /run/crucible-overlay/.keep && chown -R 1000:1000 /run/crucible-overlay
# Install the authored Git dependency in the builder, not the project overlay.
RUN git clone --quiet https://github.com/meleneth/gast.git /tmp/gast \
    && git -C /tmp/gast checkout --quiet --detach b72bf836bdfa89c71ac5250868976f351623161d \
    && cd /tmp/gast && gem build gast.gemspec \
    && gem install --no-document gast-0.1.0.gem \
    && cd / && rm -rf /tmp/gast
WORKDIR /builder
COPY backend/overlay_builder/ ./
USER 1000:1000
ENV HOME=/tmp
ENTRYPOINT ["ruby", "/builder/server.rb"]
