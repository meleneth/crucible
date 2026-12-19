# frozen_string_literal: true
require "json"

module Crucible
  module Charts
    VERSION = "0.1.0"
    class Invalid < ArgumentError; end

    def self.define(name, &block)
      builder = Builder.new(name)
      builder.instance_eval(&block)
      builder.compile
    end

    class Builder
      def initialize(name)
        @data = {version: 1, name: name.to_sym, datasets: {}, charts: {}}
      end

      def dataset(name, dimensions:)
        insert(@data[:datasets], name, dimensions.transform_keys(&:to_sym).transform_values(&:to_sym))
      end

      def chart(name, dataset:, &block)
        builder = ChartBuilder.new(dataset)
        builder.instance_eval(&block)
        insert(@data[:charts], name, builder.data)
      end

      def compile
        selections = {}
        @data[:charts].each_value do |chart|
          fields = @data[:datasets].fetch(chart[:dataset]) { raise Invalid, "Unknown dataset" }
          raise Invalid, "Chart has no marks" if chart[:marks].empty?
          chart[:marks].each do |mark|
            required = mark[:kind] == :histogram ? [:x] : [:x, :y]
            raise Invalid, "Missing encoding" unless required.all? { |key| mark[:encodings].key?(key) }
            mark[:encodings].each_value do |field|
              raise Invalid, "Unknown field #{field}" unless fields.key?(field)
            end
          end
          if (selection = chart[:selection])
            raise Invalid, "Duplicate selection" if selections.key?(selection)
            selections[selection] = chart[:dataset]
          end
        end
        @data[:charts].each_value do |chart|
          chart[:filters].each do |filter|
            raise Invalid, "Unknown or incompatible selection #{filter}" unless selections[filter] == chart[:dataset]
          end
        end
        # Snapshot with only JSON-compatible values; callers cannot change builder state.
        JSON.parse(JSON.generate(@data))
      end

      private

      def insert(hash, name, value)
        name = name.to_sym
        raise Invalid, "Duplicate #{name}" if hash.key?(name)
        hash[name] = value
      end
    end

    class ChartBuilder
      attr_reader :data

      def initialize(dataset)
        @data = {dataset: dataset.to_sym, marks: [], filters: []}
      end

      %i[line scatter histogram].each do |kind|
        define_method(kind) do |**encodings|
          unknown = encodings.keys - %i[x y color radius]
          raise Invalid, "Unknown encodings #{unknown}" unless unknown.empty?
          @data[:marks] << {kind: kind, encodings: encodings.transform_values(&:to_sym)}
        end
      end

      def selection(name, mode: :brush)
        raise Invalid, "Unsupported selection mode" unless mode == :brush
        raise Invalid, "Selection already declared" if @data[:selection]
        @data[:selection] = name.to_sym
      end

      def filter_by(name)
        @data[:filters] << name.to_sym
      end
    end
  end
end
