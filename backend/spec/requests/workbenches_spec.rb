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
    editors = page.css('[data-controller="ruby-source"] textarea')
    expect(editors.map { |field| field["id"] }).to contain_exactly("cw-source", "cw-meta-source")
    imports = JSON.parse(page.at_css('script[type="importmap"]').text).fetch("imports")
    expect(imports.keys).to include("controllers/ruby_source_controller", "highlight-core", "highlight-ruby")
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
    expect(data["charts"]["materials"]["nodes"]).to include(a_hash_including("id" => ["item", "tin"]))
    expect(head(b)["source"]).to eq("")
    expect(a.revisions.count).to eq(1)
    expect(b.revisions.count).to eq(1)
  end

  it "persists source edits and reprojects from the saved revision" do
    project = create_project
    data = head(project)
    index = data["charts"]["materials"]["edges"].index { |edge| edge["source"] == ["item", "ore"] }
    post "/projects/#{project.id}/edit_source", params: {source: "ignored client source",
      expected_revision_id: data["revision_id"], revision: data["revision"],
      operation: {kind: "attribute", view: "materials", edge: index, attribute: "quantity", value: "3"}}, as: :json
    expect(response).to have_http_status(:ok)
    updated = JSON.parse(response.body)
    expect(updated["source"]).to eq(data["source"].sub("consumes :ore, 2", "consumes :ore, 3"))
    expect(updated["charts"]["materials"]["edges"][index]["attributes"]["quantity"]).to eq(3)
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
    expect(response).to have_http_status(:unprocessable_content)
    index = data["charts"]["materials"]["edges"].index { |edge| edge["source"] == ["item", "ore"] }
    post "/projects/#{project.id}/edit_source", params: {expected_revision_id: data["revision_id"], revision: data["revision"],
      operation: {kind: "attribute", view: "materials", edge: index, attribute: "quantity", value: "0"}}, as: :json
    expect(response).to have_http_status(:unprocessable_content)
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
      fields: {display: "Copper bar", category: "bar", tier: "metalworking"}})
    expect(created["charts"]["materials"]["nodes"]).to include(a_hash_including("id" => ["item", "copper"]))
    edited = submit.call(created, {kind: "property", id: ["item", "copper"], field: "tier", value: "advanced"})
    added = submit.call(edited, {kind: "members", id: ["action", "smelt"], field: "inputs",
      members: [0, 1, {insert: {target: ["item", "copper"], attributes: {quantity: "4"}}}]})
    expect(added["source"]).to include("consumes :copper, 4")
    moved = submit.call(added, {kind: "members", id: ["action", "smelt"], field: "inputs", members: [2, 0, 1]})
    expect(moved["source"]).to match(/consumes :copper, 4.*consumes :ore, 2/m)
    removed = submit.call(moved, {kind: "members", id: ["action", "smelt"], field: "inputs", members: [1, 2]})
    expect(removed["source"]).not_to include("consumes :copper, 4")
    deleted = submit.call(removed, {kind: "delete", id: ["item", "copper"]})
    expect(deleted["charts"]["materials"]["nodes"]).not_to include(a_hash_including("id" => ["item", "copper"]))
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
      expect(response).to have_http_status(:unprocessable_content)
    end
    expect(project.revisions.count).to eq(1)
  end
  it "validates a draft without committing, and rejects invalid or stale drafts" do
    project = create_project
    first = head(project)
    draft = first["source"].sub("consumes :ore, 2", "consumes :ore, 5")
    post "/projects/#{project.id}/preview_source", params: {source: draft, seeds: first["seeds"],
      expected_revision_id: first["revision_id"]}, as: :json
    expect(response).to have_http_status(:ok)
    expect(JSON.parse(response.body)).to include("source" => draft, "base_revision_id" => first["revision_id"])
    expect(project.revisions.count).to eq(1)
    post "/projects/#{project.id}/preview_source", params: {source: "item :", seeds: [],
      expected_revision_id: first["revision_id"]}, as: :json
    expect(response).to have_http_status(:unprocessable_content)
    post "/projects/#{project.id}/preview_source", params: {source: draft, seeds: first["seeds"],
      expected_revision_id: "old"}, as: :json
    expect(response).to have_http_status(:conflict)
    expect(head(project)["source"]).to eq(first["source"])
  end

  it "persists independent categories, supplies dropdown choices, and renames references atomically" do
    project = create_project
    first = head(project)
    submit = lambda do |data, operation, status = :ok|
      post "/projects/#{project.id}/edit_source", params: {expected_revision_id: data["revision_id"],
        revision: data["revision"], operation: operation}, as: :json
      expect(response).to have_http_status(status)
      JSON.parse(response.body)
    end
    expect(first["catalogs"].find { |catalog| catalog["definition"] == "category" }["entries"]).to include(a_hash_including("id" => "bar", "count" => 2))
    created = submit.call(first, {kind: "catalog", catalog: "category", action: "define", value: "herbs", fields: {display: "Herbs"}})
    expect(created["source"]).to include("category :herbs do")
    expect(created["catalogs"].find { |catalog| catalog["definition"] == "category" }["entries"]).to include(a_hash_including("id" => "herbs", "count" => 0))
    category = created["definitions"].find { |d| d["name"] == "item" }["properties"].find { |d| d["name"] == "category" }
    expect(category["choices"]).to include({"value" => "herbs", "label" => "Herbs"})
    assigned = submit.call(created, {kind: "property", id: ["item", "tin"], field: "category", value: "herbs"})
    renamed = submit.call(assigned, {kind: "catalog", catalog: "category", action: "rename", value: "herbs", new_value: "plants"})
    expect(renamed["source"]).to include("category :plants do", "category :plants\n")
    submit.call(renamed, {kind: "catalog", catalog: "category", action: "delete", value: "plants"}, :unprocessable_content)
    expect(project.revisions.count).to eq(4)
    expect(head(project)["catalogs"].find { |catalog| catalog["definition"] == "category" }["entries"]).to include(a_hash_including("id" => "plants", "count" => 1))
  end

  it "persists named ranks, separate habitat references and coverage of material forms" do
    project = create_project
    first = head(project)
    submit = lambda do |data, operation|
      post "/projects/#{project.id}/edit_source", params: {expected_revision_id: data["revision_id"],
        revision: data["revision"], operation: operation}, as: :json
      expect(response).to have_http_status(:ok)
      JSON.parse(response.body)
    end
    expect(first["catalogs"].map { |catalog| catalog["definition"] }).to eq(%w[category tier material habitat])
    tiers = first["definitions"].find { |entry| entry["name"] == "item" }["properties"].find { |entry| entry["name"] == "tier" }
    expect(tiers["choices"]).to include({"value" => "metalworking", "label" => "Metalworking"})
    ranked = submit.call(first, {kind: "catalog", catalog: "tier", action: "define", value: "basic",
      fields: {display: "Early game", rank: "4"}})
    expect(ranked["catalogs"].find { |catalog| catalog["definition"] == "tier" }["entries"]).to include(
      a_hash_including("id" => "basic", "fields" => {"display" => "Early game", "rank" => 4}))
    renamed = submit.call(ranked, {kind: "catalog", catalog: "habitat", action: "rename", value: "lake", new_value: "freshwater"})
    expect(renamed["source"]).to include("habitat :freshwater do", "habitat :freshwater\n", "material :iron\n")
    added = submit.call(renamed, {kind: "create", definition: "item", value: "iron_sword",
      fields: {display: "Iron sword", tier: "metalworking", category: "weapon", material: "iron"}})
    matrix = added.dig("snapshot", "views", "materials", "queries", "family_coverage", "matrix")
    iron = matrix["rows"].index { |row| row["id"] == "iron" }
    expect(matrix["cells"][iron][2]).to eq({"status" => "present", "count" => 1, "records" => [["item", "iron_sword"]]})
    expect(head(project)["source"]).to eq(added["source"])
  end

  it "edits contract and project source together and restores both historical bytes" do
    project = create_project(starter: "custom")
    first = head(project)
    expect(first["contract"]["domain"]["name"]).to eq("custom")
    get "/projects/#{project.id}"
    expect(response.body).to include("cw-meta-source")
    meta = first["meta_source"].sub("property :display, :string", "property :display, :string\n    property :tier, :integer")
    source = "resource :ore do\n  display \"Ore\"\n  tier 1\nend\n"
    payload = {source: source, meta_source: meta, seeds: [], expected_revision_id: first["revision_id"]}
    post "/projects/#{project.id}/preview_source", params: payload, as: :json
    expect(response).to have_http_status(:ok)
    expect(project.revisions.count).to eq(1)
    post "/projects/#{project.id}/save_source", params: payload, as: :json
    expect(response).to have_http_status(:ok)
    saved = head(project)
    expect(saved["meta_source"]).to eq(meta)
    expect(saved["meta_revision"]).to eq(Digest::SHA256.hexdigest(meta))
    expect(saved["source"]).to eq(source)
    expect(project.revisions.count).to eq(2)
    post "/projects/#{project.id}/save_source", params: payload.merge(expected_revision_id: saved["revision_id"], meta_source: first["meta_source"]), as: :json
    expect(response).to have_http_status(:unprocessable_content)
    expect(project.revisions.count).to eq(2)
    post "/projects/#{project.id}/save_source", params: payload.merge(expected_revision_id: first["revision_id"]), as: :json
    expect(response).to have_http_status(:conflict)
    post "/projects/#{project.id}/revisions/#{first["revision_id"]}/restore", params: {expected_revision_id: saved["revision_id"]}
    expect(response).to have_http_status(:see_other)
    restored = head(project)
    expect(restored["meta_source"]).to eq(first["meta_source"])
    expect(restored["source"]).to eq(first["source"])
    expect(project.revisions.count).to eq(3)
  end

  it "allows contract-only revisions and creates an independent Fairlanes project" do
    project = create_project(starter: "fairlanes")
    first = head(project)
    expect(first["contract"]["domain"]["name"]).to eq("fairlanes")
    expect(first["definitions"].map { |d| d["name"] }).to include("monster", "skill", "material")
    meta = first["meta_source"] + "# contract note\n"
    post "/projects/#{project.id}/save_source", params: {source: first["source"], meta_source: meta,
      seeds: [], expected_revision_id: first["revision_id"]}, as: :json
    expect(response).to have_http_status(:ok)
    expect(project.revisions.count).to eq(2)
    expect(head(project)["meta_source"]).to eq(meta)
    get "/projects/#{project.id}/meta_source"
    expect(response.body).to eq(meta)
  end

  it "returns acquisition explanations and recomputes blockers for disposable seed previews" do
    project = create_project
    first = head(project)
    lookup = ->(data, id) { data["snapshot"]["views"]["materials"]["analysis"]["progression"].find { |row| row["id"] == id } }
    iron = ["item", "iron"]
    smelt = ["action", "smelt"]
    expect(lookup.call(first, iron)).to include("state" => "reachable")
    post "/projects/#{project.id}/preview_source", params: {source: first["source"], seeds: [],
      expected_revision_id: first["revision_id"]}, as: :json
    expect(response).to have_http_status(:ok)
    draft = JSON.parse(response.body)
    expect(lookup.call(draft, iron)).to include("state" => "blocked")
    expect(lookup.call(draft, smelt)["requirements"]).to include(
      a_hash_including("field" => "alternatives", "match" => "any", "satisfied" => false))
    expect(project.revisions.count).to eq(1)
    expect(lookup.call(head(project), iron)).to include("state" => "reachable")
  end

  it "projects independently named views and scopes edge edits to the named view" do
    project = create_project
    first = head(project)
    meta = first["meta_source"].sub("projection :production do", <<~PROJECTION.chomp)
      projection :outputs do
        processes :action
        focus :item
        roles :produces
      end
      projection :production do
    PROJECTION
    meta = meta.sub("workbench :rovlem_progression do", <<~META.chomp)
      workbench :rovlem_progression do
        view :audit_only, projection: :outputs do
          audit_panel :gates
        end
    META
    post "/projects/#{project.id}/save_source", params: {source: first["source"], seeds: first["seeds"],
      meta_source: meta, expected_revision_id: first["revision_id"]}, as: :json
    expect(response).to have_http_status(:ok)
    saved = head(project)
    expect(saved["charts"].keys).to contain_exactly("materials", "audit_only")
    expect(saved["snapshot"]["views"]["audit_only"]["panels"].keys).to eq(["gates"])
    expect(saved["charts"]["audit_only"]["edges"].map { |edge| edge["role"] }.uniq).to eq(["produces"])
    index = saved["charts"]["audit_only"]["edges"].index { |edge| edge["target"] == ["item", "iron"] }
    post "/projects/#{project.id}/edit_source", params: {expected_revision_id: saved["revision_id"],
      revision: saved["revision"], operation: {kind: "attribute", view: "audit_only", edge: index, attribute: "quantity", value: "4"}}, as: :json
    expect(response).to have_http_status(:ok)
    updated = head(project)
    expect(updated["charts"]["audit_only"]["edges"][index]["attributes"]["quantity"]).to eq(4)
    expect(updated["source"]).to include("produces :iron, 4")
    post "/projects/#{project.id}/edit_source", params: {expected_revision_id: updated["revision_id"],
      revision: updated["revision"], operation: {kind: "attribute", view: "missing", edge: index, attribute: "quantity", value: "5"}}, as: :json
    expect(response).to have_http_status(:unprocessable_content)
  end

  it "creates required single and collection relationships in one declaration and edits optional fields" do
    project = create_project(starter: "custom")
    first = head(project)
    meta = first["meta_source"].sub("definition :process do", <<~META.chomp)
      definition :process do
        property :note, :string, required: false
        relationship :tool, target: :resource
        relationship :backup, target: :resource, required: false
    META
    meta = meta.sub("relationship :inputs, target: :resource, many: true, required: false", "relationship :inputs, target: :resource, many: true, required: true")
    source = "resource :ore do\n  display \"Ore\"\nend\n"
    post "/projects/#{project.id}/save_source", params: {source: source, meta_source: meta, seeds: [],
      expected_revision_id: first["revision_id"]}, as: :json
    expect(response).to have_http_status(:ok)
    submit = lambda do |operation, status = :ok|
      data = head(project)
      post "/projects/#{project.id}/edit_source", params: {expected_revision_id: data["revision_id"],
        revision: data["revision"], operation: operation}, as: :json
      expect(response).to have_http_status(status)
    end
    ref = {target: ["resource", "ore"], attributes: {}}
    submit.call({kind: "create", definition: "process", value: "smelt", fields: {display: "Smelt"},
      relationships: {tool: ref, inputs: [ref]}})
    expect(head(project)["source"]).to include("tool(:ore)", "inputs([:ore])")
    submit.call({kind: "relationship", id: ["process", "smelt"], field: "backup", value: ref})
    submit.call({kind: "property", id: ["process", "smelt"], field: "note", value: "authored"})
    expect(head(project)["source"]).to include("backup(:ore)", 'note("authored")')
    submit.call({kind: "unset", id: ["process", "smelt"], field: "backup"})
    expect(head(project)["source"]).not_to include("backup(")
    submit.call({kind: "unset", id: ["process", "smelt"], field: "tool"}, :unprocessable_content)
  end

  it "recomputes pacing when authored acquisition rates and capacity change" do
    project = create_project
    first = head(project)
    pacing = first.dig("snapshot", "views", "materials", "plans", "iron_batch", "pacing")
    expect(pacing.fetch("modeled_elapsed_seconds")).to eq(1100.0)
    source = first.fetch("source").sub("acquisition_seconds 3.0", "acquisition_seconds 1.0").sub("parallel_batches 2", "parallel_batches 4")
    post "/projects/#{project.id}/save_source", params: {source: source, meta_source: first.fetch("meta_source"),
      seeds: first.fetch("seeds"), expected_revision_id: first.fetch("revision_id")}, as: :json
    expect(response).to have_http_status(:ok)
    updated = head(project)
    pacing = updated.dig("snapshot", "views", "materials", "plans", "iron_batch", "pacing")
    expect(pacing.fetch("modeled_elapsed_seconds")).to eq(550.0)
    expect(updated.fetch("meta_source")).to eq(first.fetch("meta_source"))
    expect(project.revisions.count).to eq(2)
  end

  it "persists a production plan quantity without rewriting project records" do
    project = create_project
    first = head(project)
    plan = first.dig("snapshot", "views", "materials", "plans", "iron_batch")
    expect(plan.fetch("production_seconds")).to eq(600.0)
    meta = first.fetch("meta_source").sub("quantity: 100 do", "quantity: 250 do")
    post "/projects/#{project.id}/save_source", params: {source: first.fetch("source"), meta_source: meta,
      seeds: first.fetch("seeds"), expected_revision_id: first.fetch("revision_id")}, as: :json
    expect(response).to have_http_status(:ok)
    updated = head(project)
    expect(updated.dig("snapshot", "views", "materials", "plans", "iron_batch", "production_seconds")).to eq(1500.0)
    expect(updated.fetch("source")).to eq(first.fetch("source"))
    expect(project.revisions.count).to eq(2)
  end

  it "reprojects and persists sweep sample changes without editing project records" do
    project = create_project
    first = head(project)
    result = first.dig("snapshot", "views", "materials", "queries", "production_balance")
    expect(result["sweeps"].first["points"].last["outputs"]).to eq([1, 2.0, 20.0, 40.0])
    meta = first.fetch("meta_source").sub("values: [0.5, 1.0, 1.5, 2.0]", "values: [0.5, 1.0, 1.5, 3.0]")
    post "/projects/#{project.id}/save_source", params: {source: first.fetch("source"), meta_source: meta,
      seeds: first.fetch("seeds"), expected_revision_id: first.fetch("revision_id")}, as: :json
    expect(response).to have_http_status(:ok)
    updated = head(project)
    point = updated.dig("snapshot", "views", "materials", "queries", "production_balance", "sweeps").first["points"].last
    expect(point["outputs"]).to eq([1, 2.0, 30.0, 60.0])
    expect(point["delta"]).to eq([0, 0.0, 20.0, 40.0])
    expect(updated.fetch("source")).to eq(first.fetch("source"))
    expect(project.revisions.count).to eq(2)
  end

  it "persists scenario parameter edits without modifying the project dataset" do
    project = create_project
    first = head(project)
    candidate = first.fetch("meta_source").sub("scenario :faster_production, values: {speed: 1.5}", "scenario :faster_production, values: {speed: 2.0}")
    post "/projects/#{project.id}/save_source", params: {source: first.fetch("source"), meta_source: candidate,
      seeds: first.fetch("seeds"), expected_revision_id: first.fetch("revision_id")}, as: :json
    expect(response).to have_http_status(:ok)
    updated = head(project)
    result = updated.dig("snapshot", "views", "materials", "queries", "production_balance")
    expect(result["scenarios"].find { |row| row["id"] == "faster_production" }["totals"]).to eq([2.0, 20.0, 40.0])
    expect(result["scenarios"].first["totals"]).to eq([2.0, 10.0, 20.0])
    expect(updated.fetch("source")).to eq(first.fetch("source"))
    expect(project.revisions.count).to eq(2)
  end

  it "recomputes persisted recipe economics after an authored duration edit" do
    project = create_project
    first = head(project)
    result = first.dig("snapshot", "views", "materials", "queries", "recipe_economics")
    expect(result.fetch("rows").first.fetch("values")).to eq([6.0, 7.0, 9.0, 2.0, 10.0])
    expect(result.fetch("totals")).to eq([2.0, 1])
    post "/projects/#{project.id}/save_source", params: {source: first.fetch("source").sub("duration_seconds 6.0", "duration_seconds 12.0"),
      meta_source: first.fetch("meta_source"), seeds: first.fetch("seeds"), expected_revision_id: first.fetch("revision_id")}, as: :json
    expect(response).to have_http_status(:ok)
    updated = head(project)
    expect(updated.dig("snapshot", "views", "materials", "queries", "recipe_economics", "rows").first.fetch("values")).to eq([12.0, 7.0, 9.0, 2.0, 5.0])
    expect(updated.fetch("meta_source")).to eq(first.fetch("meta_source"))
    expect(project.revisions.count).to eq(2)
  end

  it "reprojects and persists a named query without rewriting project records" do
    project = create_project
    first = head(project)
    result = first.dig("snapshot", "views", "materials", "queries", "material_catalog")
    expect(result.fetch("count")).to be > 0
    meta = first.fetch("meta_source").sub("query :material_catalog, from: :item do",
      "query :material_catalog, from: :item do\n      where :tier_rank, :gte, 999")
    post "/projects/#{project.id}/save_source", params: {source: first.fetch("source"), meta_source: meta,
      seeds: first.fetch("seeds"), expected_revision_id: first.fetch("revision_id")}, as: :json
    expect(response).to have_http_status(:ok)
    updated = head(project)
    expect(updated.dig("snapshot", "views", "materials", "queries", "material_catalog", "count")).to eq(0)
    expect(updated.dig("snapshot", "views", "materials", "queries", "missing_sources", "count")).to eq(0)
    expect(updated.fetch("source")).to eq(first.fetch("source"))
    expect(project.revisions.count).to eq(2)
  end

  it "projects and persists authored project design surfaces with normal revision locking" do
    project = create_project
    first = head(project)
    expect(first.dig("snapshot", "views", "materials", "surface", "id")).to eq("workspace")
    candidate = first.fetch("meta_source").sub('display: "Production actions"', 'display: "Recipes"')
    post "/projects/#{project.id}/save_source", params: {source: first.fetch("source"), meta_source: candidate,
      seeds: first.fetch("seeds"), expected_revision_id: first.fetch("revision_id")}, as: :json
    expect(response).to have_http_status(:ok)
    updated = head(project)
    expect(updated.dig("snapshot", "views", "materials", "surface", "children", 0, "children", 1, "display")).to eq("Recipes")
    expect(updated.fetch("source")).to eq(first.fetch("source"))
    expect(project.revisions.count).to eq(2)
  end

  it "previews and persists the language lab's authored editor composition" do
    project = create_project(name: "Language design", starter: "meta_language")
    first = head(project)
    surface = first.fetch("editor_design").fetch("meta_editor")
    expect(surface).to eq(first.dig("meta_editor", "language", "surfaces", "meta_editor"))
    source = first.fetch("source").sub('display "Inspect current draft"', 'display "Parse my draft"')
    post "/projects/#{project.id}/save_source", params: {source: source, seeds: [],
      expected_revision_id: first.fetch("revision_id")}, as: :json
    expect(response).to have_http_status(:ok)
    updated = head(project)
    expect(updated.dig("editor_design", "meta_editor", "children", 0, "display")).to eq("Parse my draft")
    expect(updated.dig("meta_editor", "language", "surfaces", "meta_editor", "children", 0, "display")).to eq("Inspect current draft")
    invalid = source.sub("command :inspect", "command :eval")
    post "/projects/#{project.id}/save_source", params: {source: invalid, seeds: [],
      expected_revision_id: updated.fetch("revision_id")}, as: :json
    expect(response).to have_http_status(:unprocessable_content)
    expect(project.revisions.count).to eq(2)
  end

  it "transforms a meta draft without persisting and permits incomplete contracts" do
    project = create_project
    first = head(project)
    editor = first["meta_editor"]
    domain = editor["tree"].find { |node| node["token"] == "domain" }
    post "/projects/#{project.id}/meta_draft", params: {source: editor["source"], expected_revision: editor["revision"],
      operation: {kind: "insert", path: domain["path"], token: "definition", arguments: [":extra"]}}, as: :json
    expect(response).to have_http_status(:ok)
    candidate = JSON.parse(response.body)["editor"]
    expect(candidate["source"]).to include("definition :extra do")
    expect(project.revisions.count).to eq(1)
    expect(head(project)["meta_source"]).to eq(first["meta_source"])
    post "/projects/#{project.id}/meta_draft", params: {source: "domain :incomplete do\nend\n"}, as: :json
    expect(response).to have_http_status(:ok)
    expect(project.revisions.count).to eq(1)
  end
end
