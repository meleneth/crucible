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
  projection :design do
    processes :enemy
    focus :section, :duration, :asteroids, :boss
  end
end

grammar do
  native_record :enemy, form: :block, within: :level, receiver: "Vectorburn::Levels"
  native_record :section, within: :level, receiver: "Vectorburn::Levels", identity: :ordinal
  native_record :duration, within: :level, receiver: "Vectorburn::Levels", identity: :singleton
  native_record :asteroids, within: :level, receiver: "Vectorburn::Levels", identity: :singleton
  native_record :boss, within: :level, receiver: "Vectorburn::Levels", identity: :singleton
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
      layout :workspace, binding: :tabs do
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
