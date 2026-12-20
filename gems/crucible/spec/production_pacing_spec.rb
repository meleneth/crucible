# frozen_string_literal: true
require "spec_helper"
require "crucible"

RSpec.describe Crucible::ProductionPacing do
  let(:meta) { Crucible::Labs.rovlem_meta_source }
  let(:source) { Crucible::Labs.rovlem_compact_source }

  def plan(text = source, candidate = meta, seeds: [])
    contract = Crucible::MetaSource.new(candidate)
    document = Crucible::Source.new(contract.domain, text, grammar: contract.grammar)
    contract.workbench.snapshot(document, seeds: {materials: seeds}, catalog: true)[:views][:materials][:plans][:iron_batch]
  end

  it "separates serial procurement, batch work, parallel waves and conditional elapsed time" do
    result = plan
    pacing = result[:pacing]
    expect(result[:production_seconds]).to eq(600.0)
    expect(pacing[:status]).to eq(:estimated)
    expect(pacing[:gate_status]).to eq(:blocked)
    expect(pacing[:acquisitions]).to eq([
      {id: [:item, :coal], quantity: 100, seconds_per_unit: 2.0, seconds: 200.0},
      {id: [:item, :ore], quantity: 200, seconds_per_unit: 3.0, seconds: 600.0}
    ])
    expect(pacing[:stages]).to eq([
      {index: 0, process: [:action, :smelt], batches: 100, capacity: 2, waves: 50, seconds_per_batch: 6.0, seconds: 300.0}
    ])
    expect(pacing.values_at(:acquisition_seconds, :production_elapsed_seconds, :modeled_elapsed_seconds)).to eq([800.0, 300.0, 1100.0])
    expect(pacing[:units_per_hour]).to be_within(0.000001).of(327.272727)
    expect(pacing[:bottlenecks].map { |row| [row[:id], row[:seconds]] }).to eq([
      [[:item, :ore], 600.0], [[:action, :smelt], 300.0], [[:item, :coal], 200.0]
    ])
    expect(pacing[:bottlenecks].sum { |row| row[:share] }).to be_within(0.000001).of(1.0)
    expect(pacing).to be_frozen
    gated = plan(source, meta, seeds: [[:milestone, :smithing_20], [:milestone, :forge]])[:pacing]
    expect(gated[:gate_status]).to eq(:reachable)
    expect(gated[:modeled_elapsed_seconds]).to eq(1100.0)
  end

  it "rounds partial waves up and assumes one lane only when capacity is not supplied" do
    candidate = meta.sub("quantity: 100 do", "quantity: 101 do")
    result = plan(source, candidate)[:pacing]
    expect(result[:stages].first.values_at(:batches, :waves, :seconds)).to eq([101, 51, 306.0])
    expect(result[:modeled_elapsed_seconds]).to eq(1114.0)
    serial = plan(source.sub("parallel_batches 2", ""))[:pacing]
    expect(serial[:stages].first.values_at(:capacity, :waves, :seconds)).to eq([1, 100, 600.0])
    expect(serial[:modeled_elapsed_seconds]).to eq(1400.0)
  end

  it "does not invent procurement times or hide unknown bottlenecks" do
    unknown = plan(source.sub("acquisition_seconds 3.0", ""))[:pacing]
    expect(unknown[:status]).to eq(:unknown)
    expect(unknown[:acquisition_seconds]).to be_nil
    expect(unknown[:production_elapsed_seconds]).to eq(300.0)
    expect(unknown[:modeled_elapsed_seconds]).to be_nil
    expect(unknown[:units_per_hour]).to be_nil
    expect(unknown[:bottlenecks].last).to include(id: [:item, :ore], seconds: nil)
    expect(unknown[:bottlenecks].none? { |row| row.key?(:share) }).to be(true)
    instant = plan(source.sub("acquisition_seconds 3.0", "acquisition_seconds 0.0"))[:pacing]
    expect(instant[:acquisition_seconds]).to eq(200.0)
    expect(instant[:modeled_elapsed_seconds]).to eq(500.0)
    missing = plan("")[:pacing]
    expect(missing.values_at(:status, :gate_status, :modeled_elapsed_seconds)).to eq([:unresolved, :unresolved, nil])
  end

  it "aggregates repeated production stages by process without treating separate stages as simultaneous" do
    added = <<~DSL
      action :mine_coal do
        label "Mine coal"
        duration_seconds 4.0
        parallel_batches 3
        consumes :tin, 2
        produces :coal, 3
        produces :ore, 2
      end
    DSL
    pacing = plan(source + added)[:pacing]
    expect(pacing[:stages].map { |stage| stage.values_at(:batches, :waves, :seconds) }).to eq([
      [34, 12, 48.0], [66, 22, 88.0], [100, 50, 300.0]
    ])
    expect(pacing[:bottlenecks].find { |row| row[:id] == [:action, :mine_coal] }[:seconds]).to eq(136.0)
    expect(pacing[:modeled_elapsed_seconds]).to eq(1236.0)
  end

  it "supports custom schema field bindings and authors its widget through the language dataset" do
    candidate = meta.sub("quantity: 100 do", "quantity: 100, acquisition_field: :unit_value, capacity_field: :missing do")
    pacing = plan(source, candidate)[:pacing]
    expect(pacing[:acquisition_seconds]).to eq(700.0)
    expect(pacing[:production_elapsed_seconds]).to eq(600.0)
    expect(pacing[:modeled_elapsed_seconds]).to eq(1300.0)
    editor = Crucible::MetaDocument.new(meta).snapshot
    expect(editor[:language][:contexts][:view][:declarations][:plan][:keywords].map { |slot| slot[:token] }).to include(:acquisition_field, :capacity_field)
    expect(editor[:choices][:global][:project_widgets]).to include(":production_pacing")
  end
end
