# frozen_string_literal: true
require "rails_helper"

RSpec.describe "Workbench preview", type: :request do
  it "serves the browser shell and revision-bound initial fixture" do
    get "/"
    expect(response).to have_http_status(:ok)
    expect(response.body).to include('data-controller="workbench"')
    get "/workbench/initial"
    expect(response).to have_http_status(:ok)
    data = JSON.parse(response.body)
    expect(data["source"]).to include("consumes :ore, 2")
    expect(data["revision"]).to eq(Digest::SHA256.hexdigest(data["source"]))
    expect(data["chart"]["nodes"]).to include(a_hash_including("id" => ["item", "tin"]))
    expect(data["snapshot"]["views"]["materials"]["inspectors"]).not_to be_empty
  end

  it "edits an attributed relationship through the source contract and reprojects" do
    get "/workbench/initial"
    data = JSON.parse(response.body)
    index = data["chart"]["edges"].index { |edge| edge["source"] == ["item", "ore"] }
    post "/workbench/edit", params: {source: data["source"], seeds: data["seeds"], revision: data["revision"],
      operation: {kind: "attribute", edge: index, attribute: "quantity", value: "3"}}, as: :json
    expect(response).to have_http_status(:ok)
    updated = JSON.parse(response.body)
    expect(updated["source"]).to eq(data["source"].sub("consumes :ore, 2", "consumes :ore, 3"))
    expect(updated["chart"]["edges"][index]["attributes"]["quantity"]).to eq(3)
    expect(updated["revision"]).not_to eq(data["revision"])
    get "/workbench/initial"
    expect(JSON.parse(response.body)["source"]).to eq(data["source"])
  end

  it "rejects invalid edits, stale revisions and executable source" do
    get "/workbench/initial"
    data = JSON.parse(response.body)
    post "/workbench/edit", params: {source: data["source"], seeds: data["seeds"], revision: "stale",
      operation: {kind: "rename", id: ["item", "ore"], value: "rich_ore"}}, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
    post "/workbench/preview", params: {source: "system('echo bad')", seeds: []}, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it "renames an existing identity and updates the transient starting-resource keys" do
    get "/workbench/initial"
    data = JSON.parse(response.body)
    post "/workbench/edit", params: {source: data["source"], seeds: data["seeds"], revision: data["revision"],
      operation: {kind: "rename", id: ["item", "ore"], value: "rich_ore"}}, as: :json
    expect(response).to have_http_status(:ok)
    updated = JSON.parse(response.body)
    expect(updated["source"]).to include("item :rich_ore do", "consumes :rich_ore, 2")
    expect(updated["seeds"]).to include(["item", "rich_ore"])
    expect(updated["seeds"]).not_to include(["item", "ore"])
  end
end
