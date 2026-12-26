# frozen_string_literal: true

module Crucible
  # Lab templates are declarative domain contracts plus independent reference
  # calculations, not claims about the current native game implementation.
  module Labs
    def self.names = %i[fairlanes rovlem rovlem_progression].freeze

    def self.fetch(name)
      case name.to_sym
      when :fairlanes then fairlanes
      when :rovlem then rovlem
      when :rovlem_progression then rovlem_progression
      else raise Invalid, "Unknown lab #{name}"
      end
    end

    NATIVE_IMPORTS = Crucible.freeze_tree({
      "fairlanes_content" => {name: "Fairlanes — Content and balance", commit: "08ec058160401f4510525ca4076eeacef677d332", path: "scripts/fairlanes_content_declarations.rb"},
      "fairlanes_story" => {name: "Fairlanes — Story", commit: "08ec058160401f4510525ca4076eeacef677d332", path: "scripts/fairlanes_story_declarations.rb"},
      "vectorburn_level" => {name: "Vectorburn — Level design", commit: "0b6201036e45cd029e8ad2b738c4f879b7ae6399", path: "levels/intro.rb"},
      "vectorburn_weapons" => {name: "Vectorburn — Weapon balance", commit: "0b6201036e45cd029e8ad2b738c4f879b7ae6399", path: "weapons/special.rb"},
      "abstract_motifs" => {name: "Abstract Motifs — Organism design", commit: "c5b76d2b39559a213c3e16e032415c7908c6f7db", path: "examples/organism.rb",
        dependency: {name: "abstract_motifs", url: "https://github.com/meleneth/abstract_motifs.git", ref: "c5b76d2b39559a213c3e16e032415c7908c6f7db", require: "abstract_motifs"}}
    })

    def self.native_import(starter)
      NATIVE_IMPORTS.fetch(starter) { raise Invalid, "Unknown native starter" }
      base = File.join(__dir__, "imports", starter)
      {meta_source: File.read("#{base}.meta.rb", encoding: "UTF-8"),
        source: File.read("#{base}.rb", encoding: "UTF-8")}
    end

    def self.fairlanes
      Crucible.domain(:fairlanes) do
        semantic_type :probability, base: :decimal, minimum: 0, maximum: 1
        semantic_type :seconds, base: :decimal, minimum: 0
        semantic_type :positive_count, base: :integer, minimum: 1
        definition :skill do
          property :display, :string
          property :learn_chance, :probability
          property :base_effect, :integer
        end
        definition :monster do
          property :display, :string
          property :hp, :positive_count
          property :level, :positive_count
          relationship :known_skills, target: :skill, many: true
          operation :encounter, inputs: {seed: :integer}, outputs: {elapsed: :seconds}
        end
        definition :equipment_stat_policy do
          property :budget_cost, :positive_count
          property :allocation_yield, :positive_count
          property :combat_value_coefficient, :integer, minimum: 0
        end
        definition :material do
          property :display, :string
          property :duration_seconds, :seconds
          property :quantity, :positive_count
          property :experience, :integer, minimum: 0
        end
        definition :location do
          property :display, :string
          relationship :areas, target: :location, many: true, required: false, kind: :containment
          relationship :available, target: %i[monster material consumable], many: true, required: false, kind: :membership
          relationship :routes, target: :location, many: true, required: false, kind: :connection
        end
        definition :consumable do
          property :display, :string
          property :magnitude, :integer
          property :duration_seconds, :seconds, required: false
        end
      end
    end

    def self.rovlem
      Crucible.domain(:rovlem) do
        semantic_type :seconds, base: :decimal, minimum: 0
        semantic_type :positive_count, base: :integer, minimum: 1
        definition :item do
          property :display, :string
          property :sell_price, :decimal, minimum: 0
        end
        definition :skill do
          property :display, :string
          property :max_level, :positive_count
        end
        definition :action do
          relationship :skill, target: :skill
          relationship :output, target: :item
          relationship :input, target: :item, required: false
          property :input_quantity, :integer, minimum: 0
          property :output_quantity, :positive_count
          property :required_level, :positive_count
          property :duration_seconds, :seconds
          property :experience, :decimal, minimum: 0
        end
        definition :location do
          property :display, :string
          relationship :areas, target: :location, many: true, required: false, kind: :containment
          relationship :available, target: %i[action item], many: true, required: false, kind: :membership
          relationship :routes, target: :location, many: true, required: false, kind: :connection
        end
        definition :upgrade do
          property :cost, :decimal, minimum: 0
          property :speed_bonus, :decimal
          property :yield_bonus, :decimal
        end
      end
    end

    # Companion design fixture, deliberately separate from the existing Rovlem
    # action contract. These are authored examples, not imported game content.
    # Editable source for the starter contract, not a second project store.
    def self.custom_meta_source
      <<~'META'
        domain :custom do
          definition :resource do
            property :display, :string
          end
          definition :process do
            property :display, :string
            relationship :inputs, target: :resource, many: true, required: false, semantic: :consumes
            relationship :outputs, target: :resource, many: true, required: false, semantic: :produces
          end
          projection :flow do
            processes :process
            focus :resource
          end
        end

        workbench :custom do
          view :flow, projection: :flow do
            dependency_graph
            content_inspector
            coverage_matrix
            audit_panel
            synchronize_selection
            surface do
              layout :workspace do
                layout :editing, binding: :columns do
                  component :catalog, widget: :record_list, binding: :records, command: :select, definition: :resource, display: "Resources"
                  component :create, widget: :record_create, binding: :definitions, command: :create, definition: :resource, display: "New record"
                  component :properties, widget: :record_properties, binding: :record, command: :edit_properties, display: "Selected properties"
                end
                component :network, widget: :dependency_graph, binding: :graph, command: :select, display: "Dependencies"
                component :audit, widget: :audit_panel, binding: :audit, display: "Progression audit"
              end
            end
          end
        end
      META
    end

    def self.fairlanes_meta_source
      <<~'META'
        domain :fairlanes do
          semantic_type :positive_count, base: :integer, minimum: 1
          semantic_type :probability, base: :decimal, minimum: 0, maximum: 1
          definition :material do
            property :display, :string
          end
          definition :skill do
            property :display, :string
            property :learn_chance, :probability
            property :base_effect, :integer
          end
          definition :monster do
            property :display, :string
            property :hp, :positive_count
            property :level, :positive_count
            relationship :known_skills, target: :skill, many: true, required: false
          end
          definition :location do
            property :display, :string
            relationship :areas, target: :location, many: true, required: false, kind: :containment
            relationship :available, target: %i[monster material], many: true, required: false, kind: :membership
          end
          definition :craft do
            property :display, :string
            relationship :ingredients, target: :material, many: true, required: false, semantic: :consumes,
              attributes: {quantity: :positive_count}
            relationship :results, target: :material, many: true, required: false, semantic: :produces,
              attributes: {quantity: :positive_count}
          end
          projection :crafting do
            processes :craft
            focus :material
          end
        end

        workbench :fairlanes do
          view :crafting, projection: :crafting do
            dependency_graph
            content_inspector
            coverage_matrix
            audit_panel
            synchronize_selection
            surface do
              layout :workspace do
                layout :editing, binding: :columns do
                  component :catalog, widget: :record_list, binding: :records, command: :select, definition: :material, display: "Materials"
                  component :create, widget: :record_create, binding: :definitions, command: :create, definition: :material, display: "New record"
                  component :properties, widget: :record_properties, binding: :record, command: :edit_properties, display: "Selected properties"
                end
                component :network, widget: :dependency_graph, binding: :graph, command: :select, display: "Dependencies"
                component :audit, widget: :audit_panel, binding: :audit, display: "Progression audit"
              end
            end
          end
        end
      META
    end

    # A separate authored project for numerical skill gates. The older
    # manufacturing fixture continues to exercise milestone and OR gates.
    def self.rovlem_skills_meta_source
      <<~'META'
        domain :rovlem_skills do
          semantic_type :level, base: :integer, minimum: 1
          semantic_type :quantity, base: :integer, minimum: 1
          definition :skill do
            property :display, :string
            property :maximum_level, :level
          end
          definition :item do
            property :display, :string
          end
          definition :action do
            property :display, :string
            property :experience, :decimal, minimum: 0
            property :duration_seconds, :decimal, minimum: 0.001
            relationship :skill, target: :skill
            relationship :requirements, target: :skill, many: true, required: false,
              semantic: :requires, attributes: {level: :level}
            relationship :inputs, target: :item, many: true, required: false,
              semantic: :consumes, attributes: {quantity: :quantity}
            relationship :outputs, target: :item, many: true, required: false,
              semantic: :produces, attributes: {quantity: :quantity}
          end
          projection :progression do
            processes :action
            focus :item, :skill
          end
        end

        grammar do
          declaration :action do
            entry :requires, into: :requirements do
              target
              keyword :level
            end
            entry :consumes, into: :inputs do
              target
              attribute :quantity
            end
            entry :produces, into: :outputs do
              target
              attribute :quantity
            end
          end
        end

        workbench :rovlem_skills do
          view :progression, projection: :progression do
            dependency_graph
            content_inspector
            audit_panel
            synchronize_selection
            query :action_rates, from: :action do
              column :experience
              column :duration_seconds
              calculate :experience_per_hour, [:divide, [:multiply, [:field, :experience], 3600], [:field, :duration_seconds]]
              column :experience_per_hour, label: "XP/hour"
            end
            surface do
              layout :workspace, binding: :tabs do
                layout :skills, binding: :columns, display: "Skills" do
                  component :skill_list, widget: :record_list, binding: :records, command: :select, definition: :skill, display: "Skills"
                  component :skill_properties, widget: :record_properties, binding: :record, command: :edit_properties, display: "Properties"
                end
                layout :actions, binding: :columns, display: "Actions" do
                  component :action_list, widget: :record_list, binding: :records, command: :select, definition: :action, display: "Actions"
                  layout :action_details do
                    component :action_properties, widget: :record_properties, binding: :record, command: :edit_properties, display: "Properties"
                    component :action_relationships, widget: :record_relationships, binding: :record, command: :edit_relationships, display: "Requirements and resources"
                  end
                end
                component :rates, widget: :query_table, binding: :query, query: :action_rates, command: :select, display: "Experience rates"
                component :graph, widget: :dependency_graph, binding: :graph, command: :select, display: "Dependency graph"
              end
            end
          end
        end
      META
    end

    def self.rovlem_skills_source
      <<~'RUBY'
        skill :mining do
          display "Mining"
          maximum_level 99
        end

        skill :smithing do
          display "Smithing"
          maximum_level 99
        end

        item :copper_ore do
          display "Copper ore"
        end

        item :iron_ore do
          display "Iron ore"
        end

        item :copper_bar do
          display "Copper bar"
        end

        item :iron_bar do
          display "Iron bar"
        end

        action :mine_copper do
          display "Mine copper"
          skill :mining
          experience 10
          duration_seconds 3
          requires :mining, level: 1
          produces :copper_ore, 1
        end

        action :mine_iron do
          display "Mine iron"
          skill :mining
          experience 25
          duration_seconds 3
          requires :mining, level: 20
          produces :iron_ore, 1
        end

        action :smelt_copper do
          display "Smelt copper"
          skill :smithing
          experience 15
          duration_seconds 4
          requires :smithing, level: 1
          consumes :copper_ore, 2
          produces :copper_bar, 1
        end

        action :smelt_iron do
          display "Smelt iron"
          skill :smithing
          experience 55
          duration_seconds 4
          requires :smithing, level: 40
          requires :mining, level: 30
          consumes :iron_ore, 2
          produces :iron_bar, 1
        end
      RUBY
    end

    def self.rovlem_meta_source
      <<~'META'
        vocabulary do
          semantic :ingredient do
            references :item
            role :consumes
            collection
            optional
            attribute :quantity, :positive_count
          end
          semantic :product do
            references :item
            role :produces
            collection
            optional
            attribute :quantity, :positive_count
          end
          semantic :prerequisite do
            references :milestone
            role :requires
            collection
            optional
          end
          semantic :facility do
            references :milestone
            role :capability
            collection
            optional
            alternatives
          end
          semantic :grant do
            references :milestone
            role :unlocks
            collection
            optional
          end
        end
        
        domain :rovlem_progression do
          semantic_type :positive_count, base: :integer, minimum: 1
          catalog :category do
          end
          catalog :tier do
            property :rank, :positive_count
          end
          catalog :material do
            property :rank, :positive_count
          end
          catalog :habitat do
          end
          definition :fish do
            property :display, :string
            classification :habitat
          end
          definition :item do
            property :display, :string
            classification :category
            classification :tier
            classification :material, required: false
            property :unit_value, :decimal, minimum: 0, required: false
            property :acquisition_seconds, :decimal, minimum: 0, required: false
          end
          definition :milestone do
            property :display, :string
          end
          definition :action do
            property :display, :string
            property :duration_seconds, :decimal, minimum: 0.001, required: false
            property :parallel_batches, :integer, minimum: 1, maximum: 10000, required: false
            consumes :inputs, :ingredient
            requires :requirements, :prerequisite
            capability :alternatives, :facility
            produces :outputs, :product
            unlocks :unlocks, :grant
          end
          projection :production do
            processes :action
            focus :item
            peers do
              same :category, :tier
            end
          end
        end
        
        grammar do
          declaration :item do
            field :label, into: :display
          end
          declaration :action do
            field :label, into: :display
            entry :consumes, into: :inputs do
              target
              attribute :quantity
            end
            entry :produces, into: :outputs do
              target
              attribute :quantity
            end
            entry :requires, into: :requirements do
              target
            end
            entry :either, into: :alternatives do
              target
            end
            entry :unlock, into: :unlocks do
              target
            end
          end
        end
        
        affordances do
          register :quantity_editor, semantic: :ingredient, provides: %i[inspect edit]
          register :dependency_inspector, semantic: :consumes, provides: %i[inspect navigate]
          register :reference_editor, semantic: :reference, provides: %i[inspect edit]
        end
        
        workbench :rovlem_progression do
          view :materials, projection: :production do
            plan :iron_batch, target: [:item, :iron], quantity: 100 do
            end
            parameter :speed, :decimal, default: 1.0, minimum: 0.001
            parameter :ingredient_cost, :decimal, default: 1.0, minimum: 0
            scenario :faster_production, values: {speed: 1.5}
            scenario :scarce_ingredients, values: {ingredient_cost: 1.5}
            scenario :combined, values: {speed: 1.5, ingredient_cost: 1.5}
            sweep :speed_curve, parameter: :speed, values: [0.5, 1.0, 1.5, 2.0]
            sweep :scarcity_curve, parameter: :ingredient_cost, values: [0.5, 1.0, 1.25, 1.5, 2.0], based_on: :faster_production
            dependency_graph
            content_inspector
            coverage_matrix
            audit_panel
            synchronize_selection
            query :material_catalog, from: :item do
              calculate :tier_rank, [:catalog, :tier, :rank]
              calculate :tier_label, [:catalog, :tier, :display]
              calculate :material_label, [:catalog, :material, :display]
              column :category
              column :tier_label
              column :material_label
              metric :progression_state, label: "Acquisition"
              order_by :tier_rank
              group_by :category
              aggregate :average_value, :mean, :unit_value, label: "Mean unit value"
              aggregate :priced, :count_present, :unit_value, label: "Priced materials"
            end
            query :family_coverage, from: :item do
              matrix :material, :category, column_values: [:ore, :bar, :weapon, :armor]
              expect_cells :iron, [:ore, :bar, :weapon, :armor]
              expect_cells :copper, [:ore, :bar, :weapon, :armor]
              expect_cells :tin, [:ore, :bar]
              exclude_cells :tin, [:weapon, :armor]
            end
            query :missing_sources, based_on: :material_catalog do
              audit :missing_producers
              column :tier_label
              column :material_label
              metric :downstream, label: "Downstream records"
              order_by :downstream, metric: true, direction: :desc
            end
            query :blocked_actions, from: :action do
              audit :blocked_processes
              metric :blocked_requirements, label: "Blocked requirements"
              order_by :blocked_requirements, metric: true, direction: :desc
            end
            query :production_balance, based_on: :recipe_economics do
              calculate :adjusted_net, [:subtract, [:calc, :output_value], [:multiply, [:calc, :input_cost], [:param, :ingredient_cost]]]
              calculate :adjusted_rate, [:multiply, [:calc, :units_per_minute], [:param, :speed]]
              calculate :net_per_minute, [:multiply, [:calc, :adjusted_net], [:multiply, [:param, :speed], [:divide, 60, [:field, :duration_seconds]]]]
              column :adjusted_net
              column :adjusted_rate
              column :net_per_minute
              aggregate :mean_net, :mean, :adjusted_net, label: "Mean net/action"
              aggregate :mean_rate, :mean, :adjusted_rate, label: "Mean output units/min"
              aggregate :mean_net_rate, :mean, :net_per_minute, label: "Mean net/min"
              compare_scenarios
              compare_sweep :speed_curve
              compare_sweep :scarcity_curve
            end
            query :recipe_economics, from: :action do
              calculate :input_cost, [:sum, [:related, :inputs, [:multiply, [:edge, :quantity], [:field, :unit_value]]]]
              calculate :output_value, [:sum, [:related, :outputs, [:multiply, [:edge, :quantity], [:field, :unit_value]]]]
              calculate :output_units, [:sum, [:related, :outputs, [:edge, :quantity]]]
              calculate :net_value, [:subtract, [:calc, :output_value], [:calc, :input_cost]]
              calculate :units_per_minute, [:multiply, 60, [:divide, [:calc, :output_units], [:field, :duration_seconds]]]
              column :duration_seconds, label: "Seconds"
              column :input_cost
              column :output_value
              column :net_value
              column :units_per_minute, label: "Output units/min"
              aggregate :average_net, :mean, :net_value, label: "Average listed net value"
              aggregate :costed_recipes, :count_present, :input_cost, label: "Recipes with known cost"
              order_by :net_value, direction: :desc
            end
            surface do
              layout :workspace, binding: :tabs do
                layout :catalogs, binding: :columns, display: "Browse records" do
                  component :materials, widget: :record_list, binding: :query, command: :select, query: :material_catalog, display: "Materials"
                  component :actions, widget: :record_list, binding: :records, command: :select, definition: :action, display: "Production actions"
                end
                layout :editing, binding: :tabs, display: "Edit records" do
                  component :new_material, widget: :record_create, binding: :definitions, command: :create, definition: :item, display: "New material"
                  component :properties, widget: :record_properties, binding: :record, command: :edit_properties, display: "Selected properties"
                  component :relationships, widget: :record_relationships, binding: :record, command: :edit_relationships, display: "Selected relationships"
                  component :progression, widget: :record_progression, binding: :record, display: "Acquisition"
                end
                layout :classification_tools, binding: :tabs, display: "Classifications" do
                  component :classification_catalogs, widget: :catalog_editor, binding: :catalogs, command: :edit_catalogs, display: "Classification catalogs"
                  component :family_coverage, widget: :classification_matrix, binding: :query, query: :family_coverage, display: "Material and item-form coverage"
                  component :material_groups, widget: :query_groups, binding: :query, query: :material_catalog, display: "Materials by category"
                end
                layout :diagnostics, binding: :tabs, display: "Diagnostics" do
                  layout :derived_checks, binding: :columns, display: "Overview" do
                    component :missing_sources_count, widget: :query_count, binding: :query, query: :missing_sources, display: "Missing sources"
                    component :blocked_actions_count, widget: :query_count, binding: :query, query: :blocked_actions, display: "Blocked actions"
                  end
                  component :missing_source_rows, widget: :query_table, binding: :query, command: :select, query: :missing_sources, display: "Missing source priorities"
                  component :blocked_action_rows, widget: :query_table, binding: :query, command: :select, query: :blocked_actions, display: "Blocked production actions"
                  component :coverage, widget: :coverage_matrix, binding: :coverage, command: :select, display: "Material coverage"
                  component :blockers, widget: :audit_panel, binding: :audit, display: "Progression audit"
                end
                layout :economics, binding: :tabs, display: "Economics" do
                  component :recipe_economics, widget: :query_table, binding: :query, command: :select, query: :recipe_economics, display: "Recipe economics"
                  component :economics_summary, widget: :query_summary, binding: :query, query: :recipe_economics, display: "Economics coverage"
                end
                layout :balance, binding: :tabs, display: "Balance" do
                  component :balance_comparison, widget: :query_compare, binding: :query, query: :production_balance, display: "Balance scenarios"
                  component :balance_sensitivity, widget: :query_sweep, binding: :query, query: :production_balance, display: "Balance sensitivity"
                end
                layout :production, binding: :tabs, display: "Production" do
                  component :iron_plan, widget: :production_plan, binding: :plan, plan: :iron_batch, display: "Iron production plan"
                  component :iron_pacing, widget: :production_pacing, binding: :plan, plan: :iron_batch, display: "Production pacing"
                  component :network, widget: :dependency_graph, binding: :graph, command: :select, display: "Production graph"
                end
              end
            end
          end
        end
      META
    end

    def self.rovlem_progression_vocabulary
      Crucible.vocabulary do
        semantic :ingredient do
          references :item
          role :consumes
          collection
          optional
          attribute :quantity, :positive_count
        end
        semantic :product do
          references :item
          role :produces
          collection
          optional
          attribute :quantity, :positive_count
        end
        semantic :prerequisite do
          references :milestone
          role :requires
          collection
          optional
        end
        semantic :facility do
          references :milestone
          role :capability
          collection
          optional
          alternatives
        end
        semantic :grant do
          references :milestone
          role :unlocks
          collection
          optional
        end
      end
    end

    def self.rovlem_progression
      Crucible.domain(:rovlem_progression, vocabulary: rovlem_progression_vocabulary) do
        semantic_type :positive_count, base: :integer, minimum: 1
        catalog :category do
        end
        catalog :tier do
          property :rank, :positive_count
        end
        catalog :material do
          property :rank, :positive_count
        end
        catalog :habitat do
        end
        definition :fish do
          property :display, :string
          classification :habitat
        end
        definition :item do
          property :display, :string
          classification :category
          classification :tier
          classification :material, required: false
          property :unit_value, :decimal, minimum: 0, required: false
          property :acquisition_seconds, :decimal, minimum: 0, required: false
        end
        definition :milestone do
          property :display, :string
        end
        definition :action do
          property :display, :string
          property :duration_seconds, :decimal, minimum: 0.001, required: false
          property :parallel_batches, :integer, minimum: 1, maximum: 10000, required: false
          consumes :inputs, :ingredient
          requires :requirements, :prerequisite
          capability :alternatives, :facility
          produces :outputs, :product
          unlocks :unlocks, :grant
        end
        projection :production do
          processes :action
          focus :item
          peers do
            same :category, :tier
          end
        end
      end
    end

    # A separate, optional grammar over the exact same domain contract.
    def self.rovlem_progression_grammar(domain)
      Crucible.grammar(domain) do
        declaration :item do
          field :label, into: :display
        end
        declaration :action do
          field :label, into: :display
          entry :consumes, into: :inputs do
            target
            attribute :quantity
          end
          entry :produces, into: :outputs do
            target
            attribute :quantity
          end
          entry :requires, into: :requirements do
            target
          end
          entry :either, into: :alternatives do
            target
          end
          entry :unlock, into: :unlocks do
            target
          end
        end
      end
    end

    def self.rovlem_progression_workbench(domain)
      affordances = Affordances.new
        .register(:quantity_editor, semantic: :ingredient, provides: %i[inspect edit])
        .register(:dependency_inspector, semantic: :consumes, provides: %i[inspect navigate])
        .register(:reference_editor, semantic: :reference, provides: %i[inspect edit])
      Crucible.workbench(:rovlem_progression, domain: domain, affordances: affordances) do
        view :materials, projection: :production do
          plan :iron_batch, target: [:item, :iron], quantity: 100 do
          end
          parameter :speed, :decimal, default: 1.0, minimum: 0.001
          parameter :ingredient_cost, :decimal, default: 1.0, minimum: 0
          scenario :faster_production, values: {speed: 1.5}
          scenario :scarce_ingredients, values: {ingredient_cost: 1.5}
          scenario :combined, values: {speed: 1.5, ingredient_cost: 1.5}
          sweep :speed_curve, parameter: :speed, values: [0.5, 1.0, 1.5, 2.0]
          sweep :scarcity_curve, parameter: :ingredient_cost, values: [0.5, 1.0, 1.25, 1.5, 2.0], based_on: :faster_production
          dependency_graph
          content_inspector
          coverage_matrix
          audit_panel
          synchronize_selection
          query :material_catalog, from: :item do
            calculate :tier_rank, [:catalog, :tier, :rank]
            calculate :tier_label, [:catalog, :tier, :display]
            calculate :material_label, [:catalog, :material, :display]
            column :category
            column :tier_label
            column :material_label
            metric :progression_state, label: "Acquisition"
            order_by :tier_rank
            group_by :category
            aggregate :average_value, :mean, :unit_value, label: "Mean unit value"
            aggregate :priced, :count_present, :unit_value, label: "Priced materials"
          end
          query :family_coverage, from: :item do
            matrix :material, :category, column_values: [:ore, :bar, :weapon, :armor]
            expect_cells :iron, [:ore, :bar, :weapon, :armor]
            expect_cells :copper, [:ore, :bar, :weapon, :armor]
            expect_cells :tin, [:ore, :bar]
            exclude_cells :tin, [:weapon, :armor]
          end
          query :missing_sources, based_on: :material_catalog do
            audit :missing_producers
            column :tier_label
            column :material_label
            metric :downstream, label: "Downstream records"
            order_by :downstream, metric: true, direction: :desc
          end
          query :blocked_actions, from: :action do
            audit :blocked_processes
            metric :blocked_requirements, label: "Blocked requirements"
            order_by :blocked_requirements, metric: true, direction: :desc
          end
          query :production_balance, based_on: :recipe_economics do
            calculate :adjusted_net, [:subtract, [:calc, :output_value], [:multiply, [:calc, :input_cost], [:param, :ingredient_cost]]]
            calculate :adjusted_rate, [:multiply, [:calc, :units_per_minute], [:param, :speed]]
            calculate :net_per_minute, [:multiply, [:calc, :adjusted_net], [:multiply, [:param, :speed], [:divide, 60, [:field, :duration_seconds]]]]
            column :adjusted_net
            column :adjusted_rate
            column :net_per_minute
            aggregate :mean_net, :mean, :adjusted_net, label: "Mean net/action"
            aggregate :mean_rate, :mean, :adjusted_rate, label: "Mean output units/min"
            aggregate :mean_net_rate, :mean, :net_per_minute, label: "Mean net/min"
            compare_scenarios
            compare_sweep :speed_curve
            compare_sweep :scarcity_curve
          end
          query :recipe_economics, from: :action do
            calculate :input_cost, [:sum, [:related, :inputs, [:multiply, [:edge, :quantity], [:field, :unit_value]]]]
            calculate :output_value, [:sum, [:related, :outputs, [:multiply, [:edge, :quantity], [:field, :unit_value]]]]
            calculate :output_units, [:sum, [:related, :outputs, [:edge, :quantity]]]
            calculate :net_value, [:subtract, [:calc, :output_value], [:calc, :input_cost]]
            calculate :units_per_minute, [:multiply, 60, [:divide, [:calc, :output_units], [:field, :duration_seconds]]]
            column :duration_seconds, label: "Seconds"
            column :input_cost
            column :output_value
            column :net_value
            column :units_per_minute, label: "Output units/min"
            aggregate :average_net, :mean, :net_value, label: "Average listed net value"
            aggregate :costed_recipes, :count_present, :input_cost, label: "Recipes with known cost"
            order_by :net_value, direction: :desc
          end
          surface do
            layout :workspace, binding: :tabs do
              layout :catalogs, binding: :columns, display: "Browse records" do
                component :materials, widget: :record_list, binding: :query, command: :select, query: :material_catalog, display: "Materials"
                component :actions, widget: :record_list, binding: :records, command: :select, definition: :action, display: "Production actions"
              end
              layout :editing, binding: :tabs, display: "Edit records" do
                component :new_material, widget: :record_create, binding: :definitions, command: :create, definition: :item, display: "New material"
                component :properties, widget: :record_properties, binding: :record, command: :edit_properties, display: "Selected properties"
                component :relationships, widget: :record_relationships, binding: :record, command: :edit_relationships, display: "Selected relationships"
                component :progression, widget: :record_progression, binding: :record, display: "Acquisition"
              end
              layout :classification_tools, binding: :tabs, display: "Classifications" do
                component :classification_catalogs, widget: :catalog_editor, binding: :catalogs, command: :edit_catalogs, display: "Classification catalogs"
                component :family_coverage, widget: :classification_matrix, binding: :query, query: :family_coverage, display: "Material and item-form coverage"
                component :material_groups, widget: :query_groups, binding: :query, query: :material_catalog, display: "Materials by category"
              end
              layout :diagnostics, binding: :tabs, display: "Diagnostics" do
                layout :derived_checks, binding: :columns, display: "Overview" do
                  component :missing_sources_count, widget: :query_count, binding: :query, query: :missing_sources, display: "Missing sources"
                  component :blocked_actions_count, widget: :query_count, binding: :query, query: :blocked_actions, display: "Blocked actions"
                end
                component :missing_source_rows, widget: :query_table, binding: :query, command: :select, query: :missing_sources, display: "Missing source priorities"
                component :blocked_action_rows, widget: :query_table, binding: :query, command: :select, query: :blocked_actions, display: "Blocked production actions"
                component :coverage, widget: :coverage_matrix, binding: :coverage, command: :select, display: "Material coverage"
                component :blockers, widget: :audit_panel, binding: :audit, display: "Progression audit"
              end
              layout :economics, binding: :tabs, display: "Economics" do
                component :recipe_economics, widget: :query_table, binding: :query, command: :select, query: :recipe_economics, display: "Recipe economics"
                component :economics_summary, widget: :query_summary, binding: :query, query: :recipe_economics, display: "Economics coverage"
              end
              layout :balance, binding: :tabs, display: "Balance" do
                component :balance_comparison, widget: :query_compare, binding: :query, query: :production_balance, display: "Balance scenarios"
                component :balance_sensitivity, widget: :query_sweep, binding: :query, query: :production_balance, display: "Balance sensitivity"
              end
              layout :production, binding: :tabs, display: "Production" do
                component :iron_plan, widget: :production_plan, binding: :plan, plan: :iron_batch, display: "Iron production plan"
                component :iron_pacing, widget: :production_pacing, binding: :plan, plan: :iron_batch, display: "Production pacing"
                component :network, widget: :dependency_graph, binding: :graph, command: :select, display: "Production graph"
              end
            end
          end
        end
      end
    end

    def self.rovlem_compact_source
      <<~RUBY
        category :ore do
          display "Ore"
        end
        category :fuel do
          display "Fuel"
        end
        category :bar do
          display "Bar"
        end
        category :tool do
          display "Tool"
        end
        category :machine do
          display "Machine"
        end
        category :component do
          display "Component"
        end
        category :byproduct do
          display "Byproduct"
        end
        category :weapon do
          display "Weapon"
        end
        category :armor do
          display "Armor"
        end
        tier :basic do
          display "Basic"
          rank 1
        end
        tier :metalworking do
          display "Metalworking"
          rank 2
        end
        tier :advanced do
          display "Advanced"
          rank 3
        end
        material :iron do
          display "Iron"
          rank 2
        end
        material :tin do
          display "Tin"
          rank 1
        end
        material :copper do
          display "Copper"
          rank 1
        end
        habitat :lake do
          display "Lake"
        end
        habitat :river do
          display "River"
        end
        habitat :ocean do
          display "Ocean"
        end
        item :ore do
          label "Iron ore"
          category :ore
          tier :metalworking
          material :iron
          unit_value 2.0
          acquisition_seconds 3.0
        end
        item :coal do
          label "Coal"
          category :fuel
          tier :basic
          unit_value 3.0
          acquisition_seconds 2.0
        end
        item :iron do
          label "Iron bars"
          category :bar
          tier :metalworking
          material :iron
          unit_value 9.0
          acquisition_seconds 8.0
        end
        item :tin do
          label "Tin bars"
          category :bar
          tier :metalworking
          material :tin
          unit_value 7.0
          acquisition_seconds 4.0
        end
        fish :perch do
          display "Perch"
          habitat :lake
        end
        fish :trout do
          display "Trout"
          habitat :river
        end
        fish :herring do
          display "Herring"
          habitat :ocean
        end
        milestone :smithing_20 do
          display "Smithing 20"
        end
        milestone :furnace do
          display "Furnace"
        end
        milestone :forge do
          display "Forge"
        end
        action :smelt do
          label "Smelt iron"
          duration_seconds 6.0
          parallel_batches 2
          consumes :ore, 2 # ore required per smelt
          consumes :coal, 1
          requires :smithing_20
          either :furnace
          either :forge
          produces :iron, 1
        end
      RUBY
    end

    # A canonical source fixture deliberately includes an unused product, an
    # isolated peer, a missing producer and an unseeded circular progression.
    def self.rovlem_progression_source
      <<~RUBY
        category :ore do
          display "Ore"
        end
        category :fuel do
          display "Fuel"
        end
        category :bar do
          display "Bar"
        end
        category :tool do
          display "Tool"
        end
        category :machine do
          display "Machine"
        end
        category :component do
          display "Component"
        end
        category :byproduct do
          display "Byproduct"
        end
        category :weapon do
          display "Weapon"
        end
        category :armor do
          display "Armor"
        end
        tier :basic do
          display "Basic"
          rank 1
        end
        tier :metalworking do
          display "Metalworking"
          rank 2
        end
        tier :advanced do
          display "Advanced"
          rank 3
        end
        material :iron do
          display "Iron"
          rank 2
        end
        material :tin do
          display "Tin"
          rank 1
        end
        material :copper do
          display "Copper"
          rank 1
        end
        habitat :lake do
          display "Lake"
        end
        habitat :river do
          display "River"
        end
        habitat :ocean do
          display "Ocean"
        end
        item :ore do
          display "Iron ore"
          category :ore
          tier :metalworking
          material :iron
        end
        item :coal do
          display "Coal"
          category :fuel
          tier :basic
        end
        item :iron do
          display "Iron bars"
          category :bar
          tier :metalworking
          material :iron
        end
        item :tin do
          display "Tin bars"
          category :bar
          tier :metalworking
          material :tin
        end
        item :axe do
          display "Iron axe"
          category :tool
          tier :metalworking
          material :iron
        end
        item :oil do
          display "Machine oil"
          category :fuel
          tier :metalworking
        end
        item :machine do
          display "Machine"
          category :machine
          tier :metalworking
        end
        item :gear do
          display "Machine gear"
          category :component
          tier :metalworking
        end
        item :slag do
          display "Slag"
          category :byproduct
          tier :metalworking
        end
        milestone :smithing_20 do
          display "Smithing 20"
        end
        milestone :furnace do
          display "Furnace"
        end
        milestone :forge do
          display "Forge"
        end
        action :mine do
          display "Mine iron"
          outputs [{target: :ore, attributes: {quantity: 1}}]
        end
        action :gather_coal do
          display "Gather coal"
          outputs [{target: :coal, attributes: {quantity: 1}}]
        end
        action :smelt do
          display "Smelt iron"
          inputs [{target: :ore, attributes: {quantity: 2}}, {target: :coal, attributes: {quantity: 1}}]
          requirements [:smithing_20]
          alternatives [:furnace, :forge]
          outputs [{target: :iron, attributes: {quantity: 1}}, {target: :slag, attributes: {quantity: 1}}]
        end
        action :craft_axe do
          display "Craft axe"
          inputs [{target: :iron, attributes: {quantity: 3}}]
          outputs [{target: :axe, attributes: {quantity: 1}}]
        end
        action :build_machine do
          display "Build machine"
          inputs [{target: :gear, attributes: {quantity: 1}}, {target: :oil, attributes: {quantity: 1}}]
          outputs [{target: :machine, attributes: {quantity: 1}}]
        end
        action :make_gear do
          display "Make gear"
          inputs [{target: :machine, attributes: {quantity: 1}}]
          outputs [{target: :gear, attributes: {quantity: 1}}]
        end
      RUBY
    end

    # Illustrative policy, not the actual Fairlanes C++ stacking implementation.
    def self.standard_modifiers
      Modifiers.pipeline do
        stage :base_flat, mode: :flat
        stage :increased, mode: :additive
        stage :more, mode: :multiplicative
        stage :minimum, mode: :clamp, minimum: 0
      end
    end

    # Deterministic steady-state rates; no offline simulation, RNG, inventory
    # scheduling or claim to reproduce Rovlem's original tick engine.
    def self.action_rates(duration_seconds:, output_quantity:, experience:, input_quantity: 0,
                          sell_price: 0, input_price: 0)
      duration = Modifiers.number(duration_seconds)
      output = Modifiers.number(output_quantity)
      xp = Modifiers.number(experience)
      input = Modifiers.number(input_quantity)
      sale = Modifiers.number(sell_price)
      cost = Modifiers.number(input_price)
      raise Invalid, "Duration must be positive" unless duration.positive?
      raise Invalid, "Invalid action amounts" unless output.positive? && [xp, input, sale, cost].all? { |v| v >= 0 }
      actions = 3600 / duration
      Crucible.freeze_tree({
        actions_per_hour: actions,
        output_per_hour: actions * output,
        input_per_hour: actions * input,
        experience_per_hour: actions * xp,
        net_value_per_hour: actions * (output * sale - input * cost)
      })
    end
  end
end
