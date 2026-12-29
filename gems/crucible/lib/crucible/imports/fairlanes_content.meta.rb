domain :fairlanes_content do
  definition :skill do
    property :display, :string, required: false
    property :learn_chance_percent, :decimal, required: false
    property :random_combat, :boolean, required: false
    property :flee_success_percent, :decimal, required: false
    property :execution, :symbol, required: false
    property :visual, :symbol, required: false
    property :declarative_shape, :symbol, required: false
    property :description, :string, required: false
    property :consumes_status, :symbol, required: false
    property :effect_damage, :decimal, required: false
  end
  definition :monster do
    property :display, :string, required: false
    property :hp, :decimal, required: false
    property :level, :integer, required: false
    property :cycle, :symbol, required: false
    property :pool, :symbol, required: false
    property :description, :string, required: false
  end
  definition :gear do
    property :display, :string, required: false
    property :slot, :symbol, required: false
    property :armor_kind, :symbol, required: false
    property :tier, :symbol, required: false
    property :weight, :decimal, required: false
  end
  definition :consumable do
    property :display, :string, required: false
    property :magnitude, :decimal, required: false
    property :duration_seconds, :decimal, required: false
  end
  definition :material do
    property :display, :string, required: false
    property :biome, :symbol, required: false
    property :profession, :symbol, required: false
    property :tier, :integer, required: false
    property :duration_seconds, :decimal, required: false
    property :quantity, :decimal, required: false
    property :experience, :decimal, required: false
    property :combat_drop_quantity, :decimal, required: false
  end
  definition :recipe do
    property :display, :string, required: false
    property :profession, :symbol, required: false
    property :required_proficiency, :decimal, required: false
    property :duration_seconds, :decimal, required: false
    property :experience, :decimal, required: false
  end
  definition :biome do
    property :display, :string, required: false
    property :floors, :integer, required: false
    property :pattern, :symbol, required: false
  end
  definition :status do
    property :display, :string, required: false
    property :debug_name, :string, required: false
    property :component, :string, required: false
    property :palette_index, :integer, required: false
  end
  definition :equipment_tier_policy do
    property :minimum_budget, :decimal, required: false
    property :maximum_budget, :decimal, required: false
    property :minimum_level, :integer, required: false
  end
  definition :equipment_stat_policy do
    property :budget_cost, :decimal, required: false
    property :allocation_yield, :decimal, required: false
    property :combat_value_coefficient, :decimal, required: false
  end
  definition :skill_scaling do
    property :affinity, :symbol, required: false
    property :stat, :symbol, required: false
    property :dimension, :symbol, required: false
    property :base, :integer, required: false
    property :numerator, :integer, required: false
    property :denominator, :integer, required: false
    property :cap, :integer, required: false
  end
  definition :skill_resources do
    property :resource, :symbol, required: false
    property :cost, :decimal, required: false
    property :generate_on_hit, :decimal, required: false
    property :restore_on_resolution, :decimal, required: false
    property :target_resource, :symbol, required: false
    property :target_delta, :decimal, required: false
  end
  definition :skill_study do
    property :duration_seconds, :decimal, required: false
    property :required_proficiency, :decimal, required: false
  end
  definition :encounter_pool do
  end
  definition :tower_pattern do
  end
  definition :equipment_profile do
  end
  projection :design do
    processes :skill, :monster, :recipe, :equipment_tier_policy, :equipment_stat_policy, :skill_scaling, :skill_resources, :skill_study
    focus :material, :gear, :consumable, :biome, :status, :encounter_pool, :tower_pattern, :equipment_profile
  end
end

grammar do
  native_record :skill
  native_record :monster
  native_record :gear
  native_record :consumable
  native_record :material
  native_record :recipe
  native_record :biome
  native_record :status
  native_record :equipment_tier_policy
  native_record :equipment_stat_policy
  native_record :skill_scaling
  native_record :skill_resources
  native_record :skill_study
  native_record :encounter_pool
  native_record :tower_pattern
  native_record :equipment_profile
  native_field :skill, :tags
  native_field :monster, :known_skills
  native_field :monster, :resistances
  native_field :monster, :affinities
  native_field :gear, :modifiers
  native_field :recipe, :inputs
  native_field :recipe, :output
  native_field :biome, :overrides
  native_field :encounter_pool, :lineups
  native_field :tower_pattern, :monsters
  native_field :equipment_profile, :weights, view: :weights
  native_field :equipment_profile, :kinds, view: :weights
  native_field :equipment_profile, :armor_kinds, view: :weights
  native_analysis :stat_only_scaling, kind: :capped_linear, records: :skill_scaling,
    fields: {base: :base, numerator: :numerator, denominator: :denominator, cap: :cap},
    defaults: {numerator: 0, denominator: 1, cap: 0},
    unit: "Stat (resource and affinity excluded)", samples: [0, 5, 10, 15, 20, 30, 40, 50, 60, 80, 100]
end

workbench :fairlanes_content do
  view :design, projection: :design do
    content_inspector
    query :skill_balance, from: :skill do
      column :learn_chance_percent
      column :effect_damage
      column :execution
    end
    query :monster_balance, from: :monster do
      column :hp
      column :level
      column :cycle
    end
    query :gathering_rates, from: :material do
      column :duration_seconds
      column :quantity
      column :experience
      calculate :xp_per_hour, [:divide, [:multiply, [:field, :experience], 3600], [:field, :duration_seconds]]
      column :xp_per_hour, label: "XP/hour"
    end
    surface do
      layout :workspace, binding: :navigation, display: "Browse sections" do
        layout :encounter_pool_editor, binding: :columns, display: "Encounter pool" do
          component :encounter_pool_list, widget: :record_list, binding: :records, command: :select, definition: :encounter_pool, display: "Encounter pool declarations"
          component :encounter_pool_fields, widget: :record_properties, binding: :record, command: :edit_properties, definition: :encounter_pool, display: "Source fields"
        end
        layout :tower_pattern_editor, binding: :columns, display: "Tower pattern" do
          component :tower_pattern_list, widget: :record_list, binding: :records, command: :select, definition: :tower_pattern, display: "Tower pattern declarations"
          component :tower_pattern_fields, widget: :record_properties, binding: :record, command: :edit_properties, definition: :tower_pattern, display: "Source fields"
        end
        layout :equipment_profile_editor, binding: :columns, display: "Equipment profile" do
          component :equipment_profile_list, widget: :record_list, binding: :records, command: :select, definition: :equipment_profile, display: "Equipment profile declarations"
          component :equipment_profile_fields, widget: :record_properties, binding: :record, command: :edit_properties, definition: :equipment_profile, display: "Source fields"
        end
        layout :skill_editor, binding: :columns, display: "Skill" do
          component :skill_list, widget: :record_list, binding: :records, command: :select, definition: :skill, display: "Skill declarations"
          component :skill_fields, widget: :record_properties, binding: :record, command: :edit_properties, definition: :skill, display: "Editable literals"
        end
        layout :monster_editor, binding: :columns, display: "Monster" do
          component :monster_list, widget: :record_list, binding: :records, command: :select, definition: :monster, display: "Monster declarations"
          component :monster_fields, widget: :record_properties, binding: :record, command: :edit_properties, definition: :monster, display: "Editable literals"
        end
        layout :gear_editor, binding: :columns, display: "Gear" do
          component :gear_list, widget: :record_list, binding: :records, command: :select, definition: :gear, display: "Gear declarations"
          component :gear_fields, widget: :record_properties, binding: :record, command: :edit_properties, definition: :gear, display: "Editable literals"
        end
        layout :consumable_editor, binding: :columns, display: "Consumable" do
          component :consumable_list, widget: :record_list, binding: :records, command: :select, definition: :consumable, display: "Consumable declarations"
          component :consumable_fields, widget: :record_properties, binding: :record, command: :edit_properties, definition: :consumable, display: "Editable literals"
        end
        layout :material_editor, binding: :columns, display: "Material" do
          component :material_list, widget: :record_list, binding: :records, command: :select, definition: :material, display: "Material declarations"
          component :material_fields, widget: :record_properties, binding: :record, command: :edit_properties, definition: :material, display: "Editable literals"
        end
        layout :recipe_editor, binding: :columns, display: "Recipe" do
          component :recipe_list, widget: :record_list, binding: :records, command: :select, definition: :recipe, display: "Recipe declarations"
          component :recipe_fields, widget: :record_properties, binding: :record, command: :edit_properties, definition: :recipe, display: "Editable literals"
        end
        layout :biome_editor, binding: :columns, display: "Biome" do
          component :biome_list, widget: :record_list, binding: :records, command: :select, definition: :biome, display: "Biome declarations"
          component :biome_fields, widget: :record_properties, binding: :record, command: :edit_properties, definition: :biome, display: "Editable literals"
        end
        layout :status_editor, binding: :columns, display: "Status" do
          component :status_list, widget: :record_list, binding: :records, command: :select, definition: :status, display: "Status declarations"
          component :status_fields, widget: :record_properties, binding: :record, command: :edit_properties, definition: :status, display: "Editable literals"
        end
        layout :equipment_tier_policy_editor, binding: :columns, display: "Equipment tier policy" do
          component :equipment_tier_policy_list, widget: :record_list, binding: :records, command: :select, definition: :equipment_tier_policy, display: "Equipment tier policy declarations"
          component :equipment_tier_policy_fields, widget: :record_properties, binding: :record, command: :edit_properties, definition: :equipment_tier_policy, display: "Editable literals"
        end
        layout :equipment_stat_policy_editor, binding: :columns, display: "Equipment stat policy" do
          component :equipment_stat_policy_list, widget: :record_list, binding: :records, command: :select, definition: :equipment_stat_policy, display: "Equipment stat policy declarations"
          component :equipment_stat_policy_fields, widget: :record_properties, binding: :record, command: :edit_properties, definition: :equipment_stat_policy, display: "Editable literals"
        end
        layout :skill_scaling_editor, binding: :columns, display: "Skill scaling" do
          component :skill_scaling_list, widget: :record_list, binding: :records, command: :select, definition: :skill_scaling, display: "Skill scaling declarations"
          component :skill_scaling_fields, widget: :record_properties, binding: :record, command: :edit_properties, definition: :skill_scaling, display: "Editable literals"
        end
        layout :skill_resources_editor, binding: :columns, display: "Skill resources" do
          component :skill_resources_list, widget: :record_list, binding: :records, command: :select, definition: :skill_resources, display: "Skill resources declarations"
          component :skill_resources_fields, widget: :record_properties, binding: :record, command: :edit_properties, definition: :skill_resources, display: "Editable literals"
        end
        layout :skill_study_editor, binding: :columns, display: "Skill study" do
          component :skill_study_list, widget: :record_list, binding: :records, command: :select, definition: :skill_study, display: "Skill study declarations"
          component :skill_study_fields, widget: :record_properties, binding: :record, command: :edit_properties, definition: :skill_study, display: "Editable literals"
        end
        component :skill_balance_table, widget: :query_table, binding: :query, command: :select, query: :skill_balance, display: "Skill balance"
        component :monster_balance_table, widget: :query_table, binding: :query, command: :select, query: :monster_balance, display: "Monster balance"
        component :gathering_rates_table, widget: :query_table, binding: :query, command: :select, query: :gathering_rates, display: "Gathering rates"
      end
    end
  end
end
