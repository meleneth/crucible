# frozen_string_literal: true

require_relative "manifest"
require "fileutils"
require "json"
require "socket"
require "tmpdir"
require "timeout"

SOCKET = ENV.fetch("OVERLAY_SOCKET", "/run/crucible-overlay/builder.sock")
MAX_REQUEST = 32_768
MAX_RESPONSE = 12 * 1024 * 1024
BUILD_TIMEOUT = 90
server = if ENV["OVERLAY_LISTEN_TCP"] == "1"
  TCPServer.new("0.0.0.0", 7431)
else
  File.unlink(SOCKET) if File.socket?(SOCKET)
  socket = UNIXServer.new(SOCKET)
  File.chmod(0o660, SOCKET)
  socket
end

def build(rows)
  manifest = OverlayManifest.normalize(rows)
  Dir.mktmpdir("overlay-") do |dir|
    File.write(File.join(dir, "Gemfile"), OverlayManifest.gemfile(manifest))
    File.write(File.join(dir, "manifest.json"), JSON.generate(manifest))
    env = {"PATH" => ENV.fetch("PATH"), "HOME" => dir, "BUNDLE_GEMFILE" => File.join(dir, "Gemfile"),
      "BUNDLE_PATH" => "vendor/bundle", "BUNDLE_FORCE_RUBY_PLATFORM" => "true",
      "BUNDLE_DISABLE_SHARED_GEMS" => "true", "BUNDLE_RETRY" => "0", "BUNDLE_JOBS" => "1",
      "BUNDLE_TIMEOUT" => "15", "GIT_TERMINAL_PROMPT" => "0", "GIT_CONFIG_NOSYSTEM" => "1"}
    log = File.join(dir, "build.log")
    commands = [["bundle", "install"], ["ruby", File.join(__dir__, "build.rb")]]
    commands.each do |command|
      pid = Process.spawn(env, *command, chdir: dir, unsetenv_others: true, pgroup: true, out: [log, "a"], err: [:child, :out])
      begin
        _, status = Timeout.timeout(BUILD_TIMEOUT) { Process.wait2(pid) }
        unless status.success?
          error = File.open(log, "rb") { |file| file.seek(-[file.size, 3000].min, IO::SEEK_END); file.read }
          raise OverlayManifest::Invalid, "Dependency build failed: #{error.force_encoding("UTF-8").scrub}"
        end
      ensure
        # Reap descendants, including background tasks started by gemspecs.
        Process.kill("KILL", -pid) rescue nil
        Process.wait(pid) rescue nil
      end
    end
    path = File.join(dir, "artifact.json")
    raise OverlayManifest::Invalid, "Invalid build output" if !File.file?(path) || File.size(path) > MAX_RESPONSE
    JSON.parse(File.read(path))
  end
end

loop do
  client = server.accept
  begin
    line = Timeout.timeout(5) { client.gets(MAX_REQUEST + 1) }
    raise OverlayManifest::Invalid, "Invalid build request" unless line && line.bytesize <= MAX_REQUEST && line.end_with?("\n")
    artifact = build(JSON.parse(line).fetch("manifest"))
    client.write(JSON.generate({"ok" => true, "overlay" => artifact}) + "\n")
  rescue StandardError => error
    client.write(JSON.generate({"ok" => false, "error" => error.message.to_s.byteslice(0, 4000).scrub}) + "\n") rescue nil
  ensure
    client.close
  end
end
