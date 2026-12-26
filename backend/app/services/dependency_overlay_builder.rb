# frozen_string_literal: true

require Rails.root.join("overlay_builder/manifest")
require "base64"
require "digest"
require "json"
require "socket"
require "timeout"

class DependencyOverlayBuilder
  MAX_REPLY = 12 * 1024 * 1024
  MAX_ARTIFACT = 8 * 1024 * 1024
  class Failure < StandardError; end

  def build(manifest)
    manifest = OverlayManifest.normalize(manifest)
    return nil if manifest.empty?
    reply = Timeout.timeout(200) do
      open_builder do |socket|
        socket.write(JSON.generate({"manifest" => manifest}) + "\n")
        line = socket.gets(MAX_REPLY + 1)
        raise Failure, "Invalid overlay builder response" unless line && line.bytesize <= MAX_REPLY && line.end_with?("\n")
        JSON.parse(line)
      end
    end
    raise Failure, reply.fetch("error", "Dependency build failed") unless reply["ok"] == true
    data = reply.fetch("overlay")
    artifact = Base64.strict_decode64(data.fetch("artifact"))
    digest = Digest::SHA256.hexdigest(artifact)
    unless artifact.bytesize.between?(1, MAX_ARTIFACT) && digest == data["digest"] && data["manifest"] == manifest &&
      data["ruby"] == RUBY_VERSION && data["lockfile"].is_a?(String) && data["lockfile"].bytesize <= 256 * 1024 &&
      data["resolved"].is_a?(Array) && data["resolved"].size.between?(1, 256) &&
      data["resolved"].all? { |row| valid_resolution?(row) }
      raise Failure, "Invalid or incompatible overlay artifact"
    end
    DependencyOverlay.find_or_create_by!(digest: digest) do |overlay|
      overlay.assign_attributes(ruby_version: data["ruby"], manifest: manifest, resolved: data["resolved"],
        lockfile: data["lockfile"], artifact: artifact)
    end
  rescue OverlayManifest::Invalid, JSON::ParserError, ArgumentError, KeyError, TypeError => error
    raise Failure, error.message
  rescue SystemCallError, IOError, Timeout::Error
    raise Failure, "Overlay builder unavailable or timed out; existing dependencies were not changed"
  end

  private

  def open_builder(&block)
    if (host = ENV["OVERLAY_BUILDER_HOST"]).present?
      TCPSocket.open(host, 7431, &block)
    else
      UNIXSocket.open(ENV.fetch("OVERLAY_SOCKET", "/run/crucible-overlay/builder.sock"), &block)
    end
  end

  def valid_resolution?(row)
    return false unless row.is_a?(Hash) && OverlayManifest::NAME.match?(row["name"].to_s) &&
      row["version"].is_a?(String) && row["version"].bytesize <= 80 && row["url"].is_a?(String)
    if row["commit"]
      OverlayManifest::GITHUB.match?(row["url"]) && /\A[0-9a-f]{40,64}\z/.match?(row["commit"])
    else
      row["url"] == "https://rubygems.org/gems/#{row["name"]}/versions/#{row["version"]}"
    end
  end
end
