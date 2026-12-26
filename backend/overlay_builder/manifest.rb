# frozen_string_literal: true

require "uri"

module OverlayManifest
  class Invalid < StandardError; end
  MAX_DEPENDENCIES = 12
  NAME = /\A[a-zA-Z0-9][a-zA-Z0-9_.-]{0,79}\z/
  REF = /\A[a-zA-Z0-9][a-zA-Z0-9_.\/-]{0,127}\z/
  REQUIRE_PATH = /\A[a-zA-Z0-9_][a-zA-Z0-9_.\/-]{0,127}\z/
  GITHUB = %r{\Ahttps://github\.com/([a-zA-Z0-9][a-zA-Z0-9-]{0,38})/([a-zA-Z0-9_.-]{1,100})/?\z}

  def self.normalize(rows)
    raise Invalid, "Expected at most #{MAX_DEPENDENCIES} dependencies" unless rows.is_a?(Array) && rows.size <= MAX_DEPENDENCIES
    result = rows.map do |row|
      raise Invalid, "Invalid dependency" unless row.is_a?(Hash)
      url = row.fetch("url", "").to_s.strip
      name = row.fetch("name", "").to_s.strip
      version = row.fetch("version", "").to_s.strip
      ref = row.fetch("ref", "").to_s.strip
      entry = row.fetch("require", "").to_s.strip
      raise Invalid, "Dependency fields exceed length limits" if url.bytesize > 200 || version.bytesize > 100
      if !url.empty?
        match = GITHUB.match(url)
        raise Invalid, "Use an HTTPS github.com/owner/repository URL" unless match
        repo = match[2].delete_suffix(".git")
        raise Invalid, "Invalid repository" if repo.empty? || %w[. ..].include?(repo)
        url = "https://github.com/#{match[1]}/#{repo}.git"
        name = repo if name.empty?
        raise Invalid, "Invalid Git ref" unless ref.empty? || (REF.match?(ref) && !ref.include?("..") && !ref.end_with?("/"))
        raise Invalid, "Git dependencies use a ref, not a gem version" unless version.empty?
      else
        raise Invalid, "A RubyGems dependency needs a name" if name.empty?
        raise Invalid, "Git refs require a GitHub URL" unless ref.empty?
        unless version.empty?
          require "rubygems"
          Gem::Requirement.new(*version.split(",").map(&:strip))
        end
      end
      raise Invalid, "Invalid gem name" unless NAME.match?(name)
      unless entry.empty? || (REQUIRE_PATH.match?(entry) && !entry.split("/").any? { |part| %w[. ..].include?(part) })
        raise Invalid, "Invalid require path"
      end
      {"name" => name, "url" => url, "ref" => ref, "version" => version, "require" => entry}
    rescue Gem::Requirement::BadRequirementError
      raise Invalid, "Invalid gem version constraint"
    end
    raise Invalid, "Duplicate gem names" unless result.map { |row| row["name"] }.uniq.size == result.size
    result
  end

  def self.gemfile(rows)
    lines = ['source "https://rubygems.org"']
    normalize(rows).each do |row|
      args = [row.fetch("name").inspect]
      if !row.fetch("url").empty?
        args << "git: #{row.fetch("url").inspect}"
        args << "ref: #{row.fetch("ref").inspect}" unless row.fetch("ref").empty?
      elsif !row.fetch("version").empty?
        args.concat(row.fetch("version").split(",").map { |requirement| requirement.strip.inspect })
      end
      lines << "gem #{args.join(", ")}"
    end
    lines.join("\n") + "\n"
  end
end
