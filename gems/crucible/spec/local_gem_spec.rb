# frozen_string_literal: true

require "spec_helper"

RSpec.describe "crucible" do
  it "loads the gem implementation" do
    expect { require "crucible" }.not_to raise_error
  end
end
