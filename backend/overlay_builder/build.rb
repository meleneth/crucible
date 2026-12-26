# frozen_string_literal: true

require_relative "manifest"
require "base64"
require "bundler"
require "digest"
require "find"
require "json"
require "pathname"
require "stringio"
require "zlib"

# Executed only in the isolated builder. No Rails process ever evaluates a gemspec.
module OverlayBuild
  MAX_FILES = 12_000
  MAX_BYTES = 12 * 1024 * 1024
  MAX_COMPRESSED = 8 * 1024 * 1024
  PATH_PART = /\A[a-zA-Z0-9_.+@ -]{1,200}\z/
  def self.package(manifest)
    manifest = OverlayManifest.normalize(manifest)
    specs = Bundler.load.specs.to_a.reject { |spec| spec.name == "bundler" }.sort_by(&:name)
    files = {}
    bytes = 0
    add = lambda do |relative, content|
      parts = relative.split("/")
      unless parts.all? { |part| PATH_PART.match?(part) && !%w[. ..].include?(part) }
        raise OverlayManifest::Invalid, "Unsupported gem path: #{relative}"
      end
      bytes += content.bytesize
      raise OverlayManifest::Invalid, "Dependency overlay is too large" if bytes > MAX_BYTES || files.size >= MAX_FILES
      raise OverlayManifest::Invalid, "Duplicate overlay path" if files.key?(relative)
      files[relative] = Base64.strict_encode64(content)
    end
    resolved = specs.map do |spec|
      unless spec.platform.to_s == "ruby" && spec.extensions.empty?
        raise OverlayManifest::Invalid, "#{spec.name} has unsupported native extensions/platform"
      end
      raise OverlayManifest::Invalid, "Runtime RubyGems/Bundler cannot be replaced" if %w[bundler rubygems].include?(spec.name)
      root = Pathname.new(spec.full_gem_path)
      unless root.directory? && root.realpath.to_s.start_with?(File.realpath(Dir.pwd) + "/")
        raise OverlayManifest::Invalid, "#{spec.name} did not install into the isolated bundle"
      end
      prefix = "gems/#{spec.full_name}"
      Find.find(root.to_s) do |path|
        next if path == root.to_s
        relative = Pathname.new(path).relative_path_from(root).to_s
        if relative.split("/").any? { |part| part == ".git" }
          Find.prune if File.directory?(path)
          next
        end
        raise OverlayManifest::Invalid, "Symlinks are not supported in overlays" if File.symlink?(path)
        next if File.directory?(path)
        raise OverlayManifest::Invalid, "Unsupported file in gem" unless File.file?(path)
        raise OverlayManifest::Invalid, "Native binaries are not supported" if path.match?(/\.(so|bundle|dll|dylib|wasm|o|a)\z/i)
        raise OverlayManifest::Invalid, "Dependency overlay is too large" if File.size(path) > MAX_BYTES - bytes
        add.call("#{prefix}/#{relative}", File.binread(path))
      end
      add.call("specifications/#{spec.full_name}.gemspec", spec.to_ruby)
      row = {"name" => spec.name, "version" => spec.version.to_s}
      if spec.source.is_a?(Bundler::Source::Git)
        row["url"] = spec.source.uri.to_s
        row["commit"] = spec.source.revision
      else
        row["url"] = "https://rubygems.org/gems/#{spec.name}/versions/#{spec.version}"
      end
      row
    end
    lockfile = File.read("Gemfile.lock")
    payload = {"format" => 1, "ruby" => RUBY_VERSION, "manifest" => manifest, "resolved" => resolved, "lockfile" => lockfile, "files" => files.sort.to_h}
    buffer = StringIO.new("".b)
    gzip = Zlib::GzipWriter.new(buffer)
    gzip.mtime = 0
    encoded = JSON.generate(payload)
    raise OverlayManifest::Invalid, "Serialized overlay exceeds limit" if encoded.bytesize > 18 * 1024 * 1024
    gzip.write(encoded)
    gzip.close
    artifact = buffer.string
    raise OverlayManifest::Invalid, "Compressed overlay exceeds limit" if artifact.bytesize > MAX_COMPRESSED
    {"digest" => Digest::SHA256.hexdigest(artifact), "artifact" => Base64.strict_encode64(artifact),
      "manifest" => manifest, "resolved" => resolved, "lockfile" => lockfile, "ruby" => RUBY_VERSION}
  end
end

if $PROGRAM_NAME == __FILE__
  File.write("artifact.json", JSON.generate(OverlayBuild.package(JSON.parse(File.read("manifest.json")))))
end
