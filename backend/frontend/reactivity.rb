# frozen_string_literal: true
require "carbn"
require "json"

# Shared presentation-region contract. Local draft projection uses Projection; Rails owns persistence.
module CrucibleFrontend
  class Reactivity
    GRAPH = Carbn::Graph.define do
      state :projection, initial: 0
      state :selection, initial: 0
      region :content, depends_on: %i[projection selection]
      region :categories, depends_on: [:projection]
      region :create, depends_on: [:projection]
      region :graph, depends_on: %i[projection selection]
      region :inspector, depends_on: %i[projection selection]
      region :coverage, depends_on: %i[projection selection]
      region :audit, depends_on: [:projection]
      region :seeds, depends_on: %i[projection selection]
      region :project_surface, depends_on: %i[projection selection]
    end

    def initialize
      @store = Carbn::Store.new(GRAPH)
      @store.subscribe { |regions, _revision| @regions = regions }
    end

    def invalidate(signal)
      @regions = []
      signal = signal.to_sym
      @store.set(signal, @store.get(signal) + 1)
      JSON.generate(@regions)
    end
  end
end
