# frozen_string_literal: true
require "rails_helper"

RSpec.describe "Persistent project workbench", type: :request do
  def create_project(name: "My progression lab", starter: "fixture")
    post "/projects", params: {project: {name: name, starter: starter}}
    expect(response).to have_http_status(:see_other)
    Project.find_by!(name: name)
  end

  def head(project)
    get "/projects/#{project.id}/initial"
    expect(response).to have_http_status(:ok)
    JSON.parse(response.body)
  end

  it "renders the shared ViewComponents for the project form and dynamic workbench widgets" do
    get "/"
    page = Nokogiri::HTML5(response.body)
    expect(page.at_css('input[name="project[name]"]')["class"].split).to include("border-2", "shadow-sm")
    expect(page.at_css('select[name="project[starter]"]')["class"].split).to include("border-2")
    expect(page.at_css('button[type="submit"]').text.strip).to eq("Create project")

    project = create_project
    get "/projects/#{project.id}"
    page = Nokogiri::HTML5(response.body)
    expect(page.at_css(".cw-graph-panel")["class"].split).to include("shadow-md", "bg-card")
    expect(page.at_css("#cw-source")["class"].split).to include("border-2")
    expect(page.at_css('template[data-workbench-widget="primary"] button')["class"].split).to include("bg-primary")
    expect(page.at_css('template[data-workbench-widget="danger"] button')["class"].split).to include("bg-destructive")
    expect(page.at_css('template[data-workbench-widget="table"] table tbody tr td')["class"].split).to include("align-middle")
  end

  it "creates distinct durable projects from a fixture or empty dataset" do
    get "/"
    expect(response.body).to include("New project")
    a = create_project
    b = create_project(name: "Blank", starter: "empty")
    get "/projects/#{a.id}"
    expect(response.body).to include('data-controller="workbench"', a.name)
    data = head(a)
    expect(data["source"]).to include("consumes :ore, 2")
    expect(data["revision"]).to eq(Digest::SHA256.hexdigest(data["source"]))
    expect(data["revision_id"]).to eq(a.head_revision.id)
    expect(data["chart"]["nodes"]).to include(a_hash_including("id" => ["item", "tin"]))
    expect(head(b)["source"]).to eq("")
    expect(a.revisions.count).to eq(1)
    expect(b.revisions.count).to eq(1)
  end

  it "persists source edits and reprojects from the saved revision" do
    project = create_project
    data = head(project)
    index = data["chart"]["edges"].index { |edge| edge["source"] == ["item", "ore"] }
    post "/projects/#{project.id}/edit_source", params: {source: "ignored client source",
      expected_revision_id: data["revision_id"], revision: data["revision"],
      operation: {kind: "attribute", edge: index, attribute: "quantity", value: "3"}}, as: :json
    expect(response).to have_http_status(:ok)
    updated = JSON.parse(response.body)
    expect(updated["source"]).to eq(data["source"].sub("consumes :ore, 2", "consumes :ore, 3"))
    expect(updated["chart"]["edges"][index]["attributes"]["quantity"]).to eq(3)
    expect(updated["revision_number"]).to eq(2)
    expect(head(project)["source"]).to eq(updated["source"])
    expect(project.revisions.find_by!(number: 1).source).to eq(data["source"])
  end

  it "persists raw source and seed context and prevents stale overwrites, even for identical source digests" do
    project = create_project
    first = head(project)
    post "/projects/#{project.id}/save_source", params: {source: first["source"], seeds: [],
      expected_revision_id: first["revision_id"]}, as: :json
    expect(response).to have_http_status(:ok)
    second = JSON.parse(response.body)
    expect(second["revision"]).to eq(first["revision"])
    expect(second["revision_id"]).not_to eq(first["revision_id"])
    expect(second["revision_number"]).to eq(2)
    changed = first["source"].sub("consumes :ore, 2", "consumes :ore, 5")
    post "/projects/#{project.id}/save_source", params: {source: changed, seeds: [],
      expected_revision_id: first["revision_id"]}, as: :json
    expect(response).to have_http_status(:conflict)
    expect(JSON.parse(response.body)["current_revision_id"]).to eq(second["revision_id"])
    expect(project.revisions.count).to eq(2)
    expect(head(project)["seeds"]).to eq([])
    post "/projects/#{project.id}/save_source", params: {source: changed, seeds: [],
      expected_revision_id: second["revision_id"]}, as: :json
    expect(response).to have_http_status(:ok)
    expect(head(project)["source"]).to eq(changed)
    expect(project.revisions.count).to eq(3)
  end

  it "rejects invalid source, stale edit tokens and invalid quantities without a revision" do
    project = create_project
    data = head(project)
    post "/projects/#{project.id}/edit_source", params: {expected_revision_id: "stale", revision: data["revision"],
      operation: {kind: "rename", id: ["item", "ore"], value: "rich_ore"}}, as: :json
    expect(response).to have_http_status(:conflict)
    post "/projects/#{project.id}/save_source", params: {source: "system('echo bad')", seeds: [],
      expected_revision_id: data["revision_id"]}, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
    index = data["chart"]["edges"].index { |edge| edge["source"] == ["item", "ore"] }
    post "/projects/#{project.id}/edit_source", params: {expected_revision_id: data["revision_id"], revision: data["revision"],
      operation: {kind: "attribute", edge: index, attribute: "quantity", value: "0"}}, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
    expect(project.revisions.count).to eq(1)
  end

  it "renames existing identities, updates saved seed keys, and never edits the old revision" do
    project = create_project
    data = head(project)
    post "/projects/#{project.id}/edit_source", params: {expected_revision_id: data["revision_id"], revision: data["revision"],
      operation: {kind: "rename", id: ["item", "ore"], value: "rich_ore"}}, as: :json
    expect(response).to have_http_status(:ok)
    updated = head(project)
    expect(updated["source"]).to include("item :rich_ore do", "consumes :rich_ore, 2")
    expect(updated["seeds"]).to include(["item", "rich_ore"])
    expect(project.revisions.find(data["revision_id"]).seeds).to include(["item", "ore"])
  end

  it "restores a historical snapshot as a new revision and exports the saved source" do
    project = create_project
    first = head(project)
    post "/projects/#{project.id}/save_source", params: {source: "", seeds: [],
      expected_revision_id: first["revision_id"]}, as: :json
    expect(response).to have_http_status(:ok)
    second = JSON.parse(response.body)
    get "/projects/#{project.id}/revisions"
    expect(response.body).to include("Revision 1", "Revision 2")
    post "/projects/#{project.id}/revisions/#{first["revision_id"]}/restore",
      params: {expected_revision_id: second["revision_id"]}
    expect(response).to have_http_status(:see_other)
    third = head(project)
    expect(third["source"]).to eq(first["source"])
    expect(third["seeds"]).to eq(first["seeds"])
    expect(third["revision_id"]).not_to eq(first["revision_id"])
    expect(third["revision_number"]).to eq(3)
    get "/projects/#{project.id}/source"
    expect(response.body).to eq(first["source"])
    expect(response.headers["Content-Disposition"]).to include("attachment")
  end

  it "does not create duplicate revisions for no-op saves or alter other projects" do
    a = create_project
    b = create_project(name: "Other")
    first = head(a)
    post "/projects/#{a.id}/save_source", params: {source: first["source"], seeds: first["seeds"],
      expected_revision_id: first["revision_id"]}, as: :json
    expect(response).to have_http_status(:ok)
    expect(JSON.parse(response.body)["revision_id"]).to eq(first["revision_id"])
    post "/projects/#{a.id}/save_source", params: {source: "", seeds: [],
      expected_revision_id: first["revision_id"]}, as: :json
    expect(response).to have_http_status(:ok)
    expect(head(b)["source"]).to eq(first["source"])
    expect(b.revisions.count).to eq(1)
  end
  it "creates typed records, edits primitive properties and persists relationship additions, reordering and removals" do
    project = create_project
    first = head(project)
    submit = lambda do |data, operation|
      post "/projects/#{project.id}/edit_source", params: {expected_revision_id: data["revision_id"],
        revision: data["revision"], operation: operation}, as: :json
      expect(response).to have_http_status(:ok)
      JSON.parse(response.body)
    end
    created = submit.call(first, {kind: "create", definition: "item", value: "copper",
      fields: {display: "Copper bar", category: "bar", tier: "2"}})
    expect(created["chart"]["nodes"]).to include(a_hash_including("id" => ["item", "copper"]))
    edited = submit.call(created, {kind: "property", id: ["item", "copper"], field: "tier", value: "3"})
    added = submit.call(edited, {kind: "members", id: ["action", "smelt"], field: "inputs",
      members: [0, 1, {insert: {target: ["item", "copper"], attributes: {quantity: "4"}}}]})
    expect(added["source"]).to include("consumes :copper, 4")
    moved = submit.call(added, {kind: "members", id: ["action", "smelt"], field: "inputs", members: [2, 0, 1]})
    expect(moved["source"]).to match(/consumes :copper, 4.*consumes :ore, 2/m)
    removed = submit.call(moved, {kind: "members", id: ["action", "smelt"], field: "inputs", members: [1, 2]})
    expect(removed["source"]).not_to include("consumes :copper, 4")
    deleted = submit.call(removed, {kind: "delete", id: ["item", "copper"]})
    expect(deleted["chart"]["nodes"]).not_to include(a_hash_including("id" => ["item", "copper"]))
    expect(head(project)["revision_id"]).to eq(deleted["revision_id"])
    expect(project.revisions.count).to eq(7)
  end

  it "rejects invalid member targets and referenced deletes without changing the saved revision" do
    project = create_project
    data = head(project)
    ops = [
      {kind: "members", id: ["action", "smelt"], field: "inputs",
        members: [{insert: {target: ["milestone", "forge"], attributes: {quantity: "2"}}}]},
      {kind: "members", id: ["action", "smelt"], field: "inputs",
        members: [{insert: {target: ["item", "ore"], attributes: {quantity: "0"}}}]},
      {kind: "delete", id: ["item", "ore"]}
    ]
    ops.each do |operation|
      post "/projects/#{project.id}/edit_source", params: {expected_revision_id: data["revision_id"],
        revision: data["revision"], operation: operation}, as: :json
      expect(response).to have_http_status(:unprocessable_entity)
    end
    expect(project.revisions.count).to eq(1)
  end
end
