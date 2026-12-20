# frozen_string_literal: true
require "carbn"
require "json"
require "workbench_preview"

module CrucibleFrontend
  # A transactional browser-local session using the identical Rails projection
  # adapter. Invalid source rolls back the Carbn store and its derived signals.
  class Projection
    def initialize
      graph = Carbn::Graph.define do
        state :source, initial: ""
        state :meta_source, initial: Crucible::Labs.rovlem_meta_source
        state :seeds, initial: [].freeze
        derive(:candidate, from: %i[source meta_source seeds]) do |source, meta_source, seeds|
          WorkbenchPreview.new(meta_source: meta_source).preview(source: source, seeds: seeds)
        end
        derive(:content, from: [:candidate]) { |candidate| [candidate[:category_catalog], Projection.all_content(candidate)] }
        derive(:categories, from: [:candidate]) { |candidate| [candidate[:category_catalog], candidate[:categories]] }
        derive(:create, from: [:candidate]) { |candidate| candidate[:definitions] }
        derive(:graph, from: [:candidate]) { |candidate| [candidate[:charts], Projection.analyses(candidate)] }
        derive(:inspector, from: [:candidate]) { |candidate| [Projection.views(candidate).transform_values { |view| view[:inspectors] }, candidate[:charts], candidate[:definitions], candidate[:seeds], candidate[:category_catalog]] }
        derive(:coverage, from: [:candidate]) { |candidate| [Projection.panels(candidate, :coverage_matrix), Projection.all_content(candidate)] }
        derive(:audit, from: [:candidate]) { |candidate| [Projection.panels(candidate, :audit_panel), Projection.all_content(candidate)] }
        derive(:seed_rows, from: [:candidate]) { |candidate| [candidate[:seeds], Projection.all_content(candidate)] }
        derive(:project_surface, from: [:candidate]) do |candidate|
          surfaces = Projection.views(candidate).transform_values do |view|
            [view[:surface], view[:queries], view[:plans], view[:inspectors], view[:panels], view[:analysis]] if view[:surface]
          end
          [surfaces, candidate[:charts], candidate[:definitions], candidate[:categories], candidate[:category_catalog], candidate[:seeds]]
        end
        region :project_surface, depends_on: [:project_surface]
        region :content, depends_on: [:content]
        region :categories, depends_on: [:categories]
        region :create, depends_on: [:create]
        region :graph, depends_on: [:graph]
        region :inspector, depends_on: [:inspector]
        region :coverage, depends_on: [:coverage]
        region :audit, depends_on: [:audit]
        region :seeds, depends_on: [:seed_rows]
      end
      @store = Carbn::Store.new(graph)
      @store.subscribe { |regions, _revision| @regions = regions }
    end

    def self.views(candidate) = candidate.fetch(:snapshot).fetch(:views)
    def self.analyses(candidate) = views(candidate).transform_values { |view| view[:analysis] }
    def self.panels(candidate, kind)
      views(candidate).transform_values do |view|
        view.fetch(:panels).values.find { |panel| panel[:kind] == kind }&.fetch(:data)
      end
    end

    def self.all_content(candidate)
      views(candidate).transform_values do |view|
        view.fetch(:inspectors).map do |entry|
          [entry[:id], entry[:data][:record][:fields][:display], entry[:data][:in_projection]]
        end
      end
    end

    def preview(source:, seeds:, meta_source: Crucible::Labs.rovlem_meta_source)
      prior = @store.get(:candidate)
      @regions = []
      @store.transaction do |store|
        store.set(:source, source)
        store.set(:meta_source, meta_source)
        store.set(:seeds, seeds)
      end
      {ok: true, projection: @store.get(:candidate), regions: @regions,
       previous: {revision: prior[:revision], meta_revision: prior[:meta_revision], seeds: prior[:seeds]}}
    rescue Crucible::Invalid => error
      {ok: false, error: error.message}
    end

    def meta_json(input)
      JSON.generate(Crucible::MetaDocument.handle(JSON.parse(input)))
    end

    # Wire format is data only, never interpreted as Ruby.
    def preview_json(input)
      payload = JSON.parse(input)
      JSON.generate(preview(source: payload.fetch("source"), seeds: payload.fetch("seeds"), meta_source: payload.fetch("meta_source", Crucible::Labs.rovlem_meta_source)))
    end
  end
end
