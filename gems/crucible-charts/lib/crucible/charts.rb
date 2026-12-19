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

    # Independent directed graph contract for visualization consumers.
    # IDs are either strings/symbols or nonempty tuples of those components.
    # Preserve edge metadata (including provenance) without evaluating it.
    def self.graph(name, nodes:, edges:)
      Graph.new(name, nodes, edges).compile
    end

    class Graph
      def initialize(name, nodes, edges)
        @name = name
        @nodes = nodes
        @edges = edges
      end

      def compile
        raise Invalid, "Invalid graph name" unless identifier?(@name) && !@name.is_a?(Array)
        unless @nodes.is_a?(Array) && @edges.is_a?(Array)
          raise Invalid, "Graph needs node and edge arrays"
        end
        data = normalize({version: 1, type: :graph, name: @name,
                          directed: true, nodes: @nodes, edges: @edges})
        known = {}
        data["nodes"].each do |node|
          unless node.is_a?(Hash) && identifier?(node["id"]) && node["label"].is_a?(String)
            raise Invalid, "Invalid graph node"
          end
          id = node["id"]
          raise Invalid, "Duplicate graph node #{id.inspect}" if known.key?(id)
          known[id] = true
        end
        data["edges"].each do |edge|
          unless edge.is_a?(Hash) && known.key?(edge["source"]) && known.key?(edge["target"])
            raise Invalid, "Unknown graph edge endpoint"
          end
        end
        data
      end

      private

      def identifier?(value)
        scalar = ->(id) { (id.is_a?(String) || id.is_a?(Symbol)) && !id.to_s.empty? }
        scalar.call(value) || (value.is_a?(Array) && !value.empty? && value.all?(&scalar))
      end

      def normalize(value)
        case value
        when Hash
          value.each_with_object({}) do |(key, entry), result|
            unless key.is_a?(String) || key.is_a?(Symbol)
              raise Invalid, "Expected named graph metadata"
            end
            key = key.to_s
            raise Invalid, "Duplicate graph field #{key}" if result.key?(key)
            result[key] = normalize(entry)
          end
        when Array then value.map { |entry| normalize(entry) }
        when Symbol, String then value.to_s.dup
        when Integer, TrueClass, FalseClass, NilClass then value
        when Float
          raise Invalid, "Nonfinite graph number" unless value.finite?
          value
        else
          raise Invalid, "Unsupported graph data #{value.class}"
        end
      end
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
