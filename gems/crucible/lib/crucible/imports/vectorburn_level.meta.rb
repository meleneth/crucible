domain :vectorburn_level do
  definition :enemy do
    property :health, :decimal, required: false
    property :shields, :decimal, required: false
    property :speed, :decimal, required: false
    property :size, :decimal, required: false
    property :default_behavior, :symbol, required: false
    property :special_weapon, :symbol, required: false
  end
  definition :section do
    property :from, :decimal, required: false
    property :to, :decimal, required: false
    property :floor, :decimal, required: false
    property :ceiling, :decimal, required: false
    property :far_parallax, :decimal, required: false
    property :near_parallax, :decimal, required: false
  end
  definition :duration do
    property :seconds, :integer, required: false
  end
  definition :asteroids do
    property :count, :integer, required: false
  end
  definition :boss do
    property :at, :integer, required: false
  end
  definition :flight_path do
  end
  definition :encounter do
    property :seconds, :decimal, required: false
    property :kind, :symbol, required: false
    property :count, :integer, required: false
    property :center, :decimal, required: false
    property :spacing, :decimal, required: false
    property :stagger, :integer, required: false
    property :group, :symbol, required: false
  end
  definition :supply do
    property :seconds, :decimal, required: false
    property :kind, :symbol, required: false
    property :y, :decimal, required: false
  end
  projection :design do
    processes :enemy, :flight_path, :encounter, :supply
    focus :section, :duration, :asteroids, :boss
  end
end

grammar do
  native_record :enemy, form: :block, within: :level, receiver: "Vectorburn::Levels"
  native_record :section, within: :level, receiver: "Vectorburn::Levels", identity: :ordinal
  native_record :duration, within: :level, receiver: "Vectorburn::Levels", identity: :singleton
  native_record :asteroids, within: :level, receiver: "Vectorburn::Levels", identity: :singleton
  native_record :boss, within: :level, receiver: "Vectorburn::Levels", identity: :singleton
  native_record :flight_path, form: :block, within: :level, receiver: "Vectorburn::Levels"
  native_record :encounter, token: :call, within: :level, receiver: "Vectorburn::Levels",
    record_receiver: "encounter", identity: :ordinal, positions: [:seconds, :kind, :count, :center]
  native_record :supply, token: :call, within: :level, receiver: "Vectorburn::Levels",
    record_receiver: "supply", identity: :ordinal, positions: [:seconds, :kind, :y]
  native_field :flight_path, :curve, view: :path, repeated: true
  native_analysis :authored_encounters, kind: :timeline, records: [:encounter, :supply],
    fields: {start: :seconds, label: :kind}, unit: "seconds"
  native_analysis :corridors, kind: :timeline, records: :section,
    fields: {start: :from, finish: :to}, unit: "world x"
end

workbench :vectorburn_level do
  view :design, projection: :design do
    content_inspector
    query :enemy_balance, from: :enemy do
      column :health
      column :shields
      column :speed
      column :size
      column :special_weapon
    end
    surface do
      layout :workspace, binding: :navigation, display: "Browse sections" do
        layout :flight_path_editor, binding: :columns, display: "Flight path" do
          component :flight_path_list, widget: :record_list, binding: :records, command: :select, definition: :flight_path, display: "Flight path declarations"
          component :flight_path_fields, widget: :record_properties, binding: :record, command: :edit_properties, definition: :flight_path, display: "Source fields"
        end
        layout :encounter_editor, binding: :columns, display: "Encounter" do
          component :encounter_list, widget: :record_list, binding: :records, command: :select, definition: :encounter, display: "Encounter declarations"
          component :encounter_fields, widget: :record_properties, binding: :record, command: :edit_properties, definition: :encounter, display: "Source fields"
        end
        layout :supply_editor, binding: :columns, display: "Supply" do
          component :supply_list, widget: :record_list, binding: :records, command: :select, definition: :supply, display: "Supply declarations"
          component :supply_fields, widget: :record_properties, binding: :record, command: :edit_properties, definition: :supply, display: "Source fields"
        end
        layout :enemy_editor, binding: :columns, display: "Enemy" do
          component :enemy_list, widget: :record_list, binding: :records, command: :select, definition: :enemy, display: "Enemy declarations"
          component :enemy_fields, widget: :record_properties, binding: :record, command: :edit_properties, definition: :enemy, display: "Editable literals"
        end
        layout :section_editor, binding: :columns, display: "Section" do
          component :section_list, widget: :record_list, binding: :records, command: :select, definition: :section, display: "Section declarations"
          component :section_fields, widget: :record_properties, binding: :record, command: :edit_properties, definition: :section, display: "Editable literals"
        end
        layout :duration_editor, binding: :columns, display: "Duration" do
          component :duration_list, widget: :record_list, binding: :records, command: :select, definition: :duration, display: "Duration declarations"
          component :duration_fields, widget: :record_properties, binding: :record, command: :edit_properties, definition: :duration, display: "Editable literals"
        end
        layout :asteroids_editor, binding: :columns, display: "Asteroids" do
          component :asteroids_list, widget: :record_list, binding: :records, command: :select, definition: :asteroids, display: "Asteroids declarations"
          component :asteroids_fields, widget: :record_properties, binding: :record, command: :edit_properties, definition: :asteroids, display: "Editable literals"
        end
        layout :boss_editor, binding: :columns, display: "Boss" do
          component :boss_list, widget: :record_list, binding: :records, command: :select, definition: :boss, display: "Boss declarations"
          component :boss_fields, widget: :record_properties, binding: :record, command: :edit_properties, definition: :boss, display: "Editable literals"
        end
        component :enemy_balance_table, widget: :query_table, binding: :query, command: :select, query: :enemy_balance, display: "Enemy balance"
      end
    end
  end
end
