# frozen_string_literal: true
require "spec_helper"
require_relative "../../frontend/reactivity"

RSpec.describe CrucibleFrontend::Reactivity do
  it "invalidates only selection-dependent presentation regions" do
    state = described_class.new
    expect(JSON.parse(state.invalidate(:selection))).to eq(%w[content graph inspector coverage seeds project_surface])
    expect(JSON.parse(state.invalidate(:projection))).to eq(%w[content categories create graph inspector coverage audit seeds project_surface])
  end
end
