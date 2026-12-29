domain :vectorburn_weapons do
  definition :friendly do
    property :count, :integer, required: false
    property :damage, :decimal, required: false
    property :speed, :decimal, required: false
    property :cooldown, :decimal, required: false
    property :spread, :decimal, required: false
    property :lifetime, :decimal, required: false
    property :turn_rate, :decimal, required: false
    property :blast, :decimal, required: false
    property :orbit_radius, :decimal, required: false
    property :capacity, :decimal, required: false
    property :cost, :decimal, required: false
    property :recovery, :decimal, required: false
  end
  definition :hostile do
    property :count, :integer, required: false
    property :damage, :decimal, required: false
    property :speed, :decimal, required: false
    property :cooldown, :decimal, required: false
    property :spread, :decimal, required: false
    property :lifetime, :decimal, required: false
    property :turn_rate, :decimal, required: false
    property :blast, :decimal, required: false
    property :orbit_radius, :decimal, required: false
    property :capacity, :decimal, required: false
    property :cost, :decimal, required: false
    property :recovery, :decimal, required: false
  end
  definition :defaults do
    property :capacity, :decimal, required: false
    property :cost, :decimal, required: false
    property :recovery, :decimal, required: false
    property :ranks, :integer, required: false
  end
  projection :design do
    processes :friendly, :hostile
    focus :defaults
  end
end

grammar do
  native_record :friendly, within: :weapon, identity: :parent
  native_record :hostile, within: :weapon, identity: :parent
  native_record :defaults, identity: :singleton
  native_field :friendly, :count, view: :formula,
    samples: [{rank: 1, power: 0}, {rank: 2, power: 1}, {rank: 3, power: 2}, {rank: 4, power: 3}]
  native_field :friendly, :damage, view: :formula,
    samples: [{rank: 1, power: 0}, {rank: 2, power: 1}, {rank: 3, power: 2}, {rank: 4, power: 3}]
  native_field :friendly, :blast, view: :formula,
    samples: [{rank: 1, power: 0}, {rank: 2, power: 1}, {rank: 3, power: 2}, {rank: 4, power: 3}]
  native_field :friendly, :orbit_radius, view: :formula,
    samples: [{rank: 1, power: 0}, {rank: 2, power: 1}, {rank: 3, power: 2}, {rank: 4, power: 3}]
  native_field :hostile, :count, view: :formula,
    samples: [{rank: 1, power: 0}, {rank: 2, power: 1}, {rank: 3, power: 2}, {rank: 4, power: 3}]
  native_field :hostile, :damage, view: :formula,
    samples: [{rank: 1, power: 0}, {rank: 2, power: 1}, {rank: 3, power: 2}, {rank: 4, power: 3}]
  native_field :hostile, :blast, view: :formula,
    samples: [{rank: 1, power: 0}, {rank: 2, power: 1}, {rank: 3, power: 2}, {rank: 4, power: 3}]
  native_field :hostile, :orbit_radius, view: :formula,
    samples: [{rank: 1, power: 0}, {rank: 2, power: 1}, {rank: 3, power: 2}, {rank: 4, power: 3}]
end

workbench :vectorburn_weapons do
  view :design, projection: :design do
    content_inspector
    query :friendly_balance, from: :friendly do
      column :damage
      column :cooldown
      column :cost
      column :recovery
    end
    query :hostile_balance, from: :hostile do
      column :damage
      column :cooldown
      column :cost
      column :recovery
    end
    surface do
      layout :workspace, binding: :navigation, display: "Browse sections" do
        layout :friendly_editor, binding: :columns, display: "Friendly" do
          component :friendly_list, widget: :record_list, binding: :records, command: :select, definition: :friendly, display: "Friendly declarations"
          component :friendly_fields, widget: :record_properties, binding: :record, command: :edit_properties, definition: :friendly, display: "Editable literals"
        end
        layout :hostile_editor, binding: :columns, display: "Hostile" do
          component :hostile_list, widget: :record_list, binding: :records, command: :select, definition: :hostile, display: "Hostile declarations"
          component :hostile_fields, widget: :record_properties, binding: :record, command: :edit_properties, definition: :hostile, display: "Editable literals"
        end
        layout :defaults_editor, binding: :columns, display: "Defaults" do
          component :defaults_list, widget: :record_list, binding: :records, command: :select, definition: :defaults, display: "Defaults declarations"
          component :defaults_fields, widget: :record_properties, binding: :record, command: :edit_properties, definition: :defaults, display: "Editable literals"
        end
        component :friendly_balance_table, widget: :query_table, binding: :query, command: :select, query: :friendly_balance, display: "Friendly balance"
        component :hostile_balance_table, widget: :query_table, binding: :query, command: :select, query: :hostile_balance, display: "Hostile balance"
      end
    end
  end
end
