# frozen_string_literal: true
require_relative "source"
require_relative "editor_composition"

module Crucible
  # A normal Crucible domain and dataset describe the language used to author
  # Crucible domains. The Ruby compiler's closed dispatch table remains the
  # trusted bootstrap kernel. The editor projects this authored dataset,
  # checked against that kernel, instead of duplicating call layouts in JS.
  module MetaLanguage
    CONTRACT_SOURCE = <<~'META'.freeze
      domain :meta_language do
        semantic_type :slot_index, base: :integer, minimum: 0
        definition :context do
          property :display, :string
        end
        definition :declaration do
          property :token, :symbol
          relationship :scope, target: :context, semantic: :requires
          relationship :child_scope, target: :context, required: false, semantic: :unlocks
        end
        definition :choice do
          property :value, :symbol
        end
        definition :choice_provider do
          relationship :sources, target: :declaration, many: true, required: false, semantic: :requires
          relationship :literals, target: :choice, many: true, required: false, semantic: :requires
          relationship :binding_scope, target: :declaration, required: false
          relationship :source_scope, target: :declaration, required: false
          property :binding_keyword, :symbol, required: false
          property :follow_keyword, :symbol, required: false
          relationship :follow_scope, target: :declaration, required: false
          property :follow_all, :boolean, required: false
          relationship :includes, target: :choice_provider, many: true, required: false
        end
        definition :argument do
          relationship :provider, target: :choice_provider, required: false, semantic: :requires
          relationship :declaration, target: :declaration, semantic: :requires
          property :token, :symbol
          property :placement, :symbol
          property :format, :symbol
          property :position, :slot_index
          property :required, :boolean
          property :variadic, :boolean
        end
        definition :editor_surface do
          property :display, :string
        end
        definition :editor_component do
          relationship :surface, target: :editor_surface, semantic: :requires
          relationship :parent, target: :editor_component, required: false, semantic: :requires
          property :position, :slot_index
          property :widget, :symbol
          property :binding, :symbol
          property :visible, :symbol
          property :command, :symbol, required: false
          property :display, :string, required: false
          property :submit, :string, required: false
          property :confirmation, :string, required: false
        end
        projection :language do
          processes :declaration, :argument, :choice_provider, :editor_component
          focus :context, :choice, :editor_surface
        end
      end
      
      workbench :meta_language do
        view :syntax, projection: :language do
          dependency_graph
          content_inspector
          coverage_matrix
          audit_panel
          synchronize_selection
          surface do
            layout :language_design do
              layout :catalogs, binding: :columns do
                component :declarations, widget: :record_list, binding: :records, command: :select, definition: :declaration, display: "Language declarations"
                component :providers, widget: :record_list, binding: :records, command: :select, definition: :choice_provider, display: "Choice providers"
                component :components, widget: :record_list, binding: :records, command: :select, definition: :editor_component, display: "Editor components"
              end
              layout :editing, binding: :columns do
                component :new_component, widget: :record_create, binding: :definitions, command: :create, definition: :editor_component, display: "New component"
                component :properties, widget: :record_properties, binding: :record, command: :edit_properties, display: "Selected component fields"
                component :relationships, widget: :record_relationships, binding: :record, command: :edit_relationships, display: "Selected bindings"
              end
            end
          end
        end
      end
    META
    DESCRIPTION_SOURCE = <<~'DSL'.freeze
      context :root do
        display "Workspace"
      end
      context :vocabulary do
        display "Relationship vocabulary"
      end
      context :concept do
        display "Relationship concept"
      end
      context :domain do
        display "Domain"
      end
      context :definition do
        display "Record definition"
      end
      context :projection do
        display "Dependency projection"
      end
      context :peers do
        display "Peer matching"
      end
      context :grammar do
        display "Source grammar"
      end
      context :declaration do
        display "Declaration grammar"
      end
      context :entry do
        display "Compact entry"
      end
      context :affordances do
        display "Semantic affordances"
      end
      context :workbench do
        display "Workbench"
      end
      context :view do
        display "Analysis view"
      end
      declaration :root_vocabulary do
        scope :root
        token :vocabulary
        child_scope :vocabulary
      end
      declaration :root_domain do
        scope :root
        token :domain
        child_scope :domain
      end
      argument :root_domain_positional_name do
        declaration :root_domain
        token :name
        placement :positional
        format :symbol
        position 0
        required true
        variadic false
      end
      declaration :root_grammar do
        scope :root
        token :grammar
        child_scope :grammar
      end
      declaration :root_affordances do
        scope :root
        token :affordances
        child_scope :affordances
      end
      declaration :root_workbench do
        scope :root
        token :workbench
        child_scope :workbench
      end
      argument :root_workbench_positional_name do
        declaration :root_workbench
        token :name
        placement :positional
        format :symbol
        position 0
        required true
        variadic false
      end
      declaration :vocabulary_semantic do
        scope :vocabulary
        token :semantic
        child_scope :concept
      end
      argument :vocabulary_semantic_positional_name do
        declaration :vocabulary_semantic
        token :name
        placement :positional
        format :symbol
        position 0
        required true
        variadic false
      end
      declaration :concept_references do
        scope :concept
        token :references
      end
      argument :concept_references_positional_target do
        provider :definitions
        declaration :concept_references
        token :target
        placement :positional
        format :symbol
        position 0
        required true
        variadic true
      end
      declaration :concept_role do
        scope :concept
        token :role
      end
      argument :concept_role_positional_role do
        provider :roles
        declaration :concept_role
        token :role
        placement :positional
        format :symbol
        position 0
        required true
        variadic false
      end
      declaration :concept_collection do
        scope :concept
        token :collection
      end
      declaration :concept_optional do
        scope :concept
        token :optional
      end
      declaration :concept_alternatives do
        scope :concept
        token :alternatives
      end
      declaration :concept_kind do
        scope :concept
        token :kind
      end
      argument :concept_kind_positional_kind do
        provider :kinds
        declaration :concept_kind
        token :kind
        placement :positional
        format :symbol
        position 0
        required true
        variadic false
      end
      declaration :concept_attribute do
        scope :concept
        token :attribute
      end
      argument :concept_attribute_positional_name do
        declaration :concept_attribute
        token :name
        placement :positional
        format :symbol
        position 0
        required true
        variadic false
      end
      argument :concept_attribute_positional_type do
        provider :types
        declaration :concept_attribute
        token :type
        placement :positional
        format :symbol
        position 1
        required true
        variadic false
      end
      argument :concept_attribute_keyword_minimum do
        declaration :concept_attribute
        token :minimum
        placement :keyword
        format :number
        position 2
        required false
        variadic false
      end
      argument :concept_attribute_keyword_maximum do
        declaration :concept_attribute
        token :maximum
        placement :keyword
        format :number
        position 3
        required false
        variadic false
      end
      argument :concept_attribute_keyword_required do
        declaration :concept_attribute
        token :required
        placement :keyword
        format :boolean
        position 4
        required false
        variadic false
      end
      argument :concept_attribute_keyword_unit do
        declaration :concept_attribute
        token :unit
        placement :keyword
        format :literal
        position 5
        required false
        variadic false
      end
      declaration :domain_semantic_type do
        scope :domain
        token :semantic_type
      end
      argument :domain_semantic_type_positional_name do
        declaration :domain_semantic_type
        token :name
        placement :positional
        format :symbol
        position 0
        required true
        variadic false
      end
      argument :domain_semantic_type_keyword_base do
        provider :types
        declaration :domain_semantic_type
        token :base
        placement :keyword
        format :symbol
        position 1
        required true
        variadic false
      end
      argument :domain_semantic_type_keyword_minimum do
        declaration :domain_semantic_type
        token :minimum
        placement :keyword
        format :number
        position 2
        required false
        variadic false
      end
      argument :domain_semantic_type_keyword_maximum do
        declaration :domain_semantic_type
        token :maximum
        placement :keyword
        format :number
        position 3
        required false
        variadic false
      end
      argument :domain_semantic_type_keyword_required do
        declaration :domain_semantic_type
        token :required
        placement :keyword
        format :boolean
        position 4
        required false
        variadic false
      end
      argument :domain_semantic_type_keyword_unit do
        declaration :domain_semantic_type
        token :unit
        placement :keyword
        format :literal
        position 5
        required false
        variadic false
      end
      declaration :domain_definition do
        scope :domain
        token :definition
        child_scope :definition
      end
      argument :domain_definition_positional_name do
        declaration :domain_definition
        token :name
        placement :positional
        format :symbol
        position 0
        required true
        variadic false
      end
      declaration :domain_dependency_view do
        scope :domain
        token :dependency_view
      end
      argument :domain_dependency_view_positional_name do
        declaration :domain_dependency_view
        token :name
        placement :positional
        format :symbol
        position 0
        required true
        variadic false
      end
      argument :domain_dependency_view_keyword_processes do
        provider :definitions
        declaration :domain_dependency_view
        token :processes
        placement :keyword
        format :literal
        position 1
        required true
        variadic false
      end
      argument :domain_dependency_view_keyword_focus do
        provider :definitions
        declaration :domain_dependency_view
        token :focus
        placement :keyword
        format :literal
        position 2
        required true
        variadic false
      end
      argument :domain_dependency_view_keyword_roles do
        provider :roles
        declaration :domain_dependency_view
        token :roles
        placement :keyword
        format :literal
        position 3
        required false
        variadic false
      end
      argument :domain_dependency_view_keyword_adjacent_by do
        declaration :domain_dependency_view
        token :adjacent_by
        placement :keyword
        format :literal
        position 4
        required false
        variadic false
      end
      declaration :domain_projection do
        scope :domain
        token :projection
        child_scope :projection
      end
      argument :domain_projection_positional_name do
        declaration :domain_projection
        token :name
        placement :positional
        format :symbol
        position 0
        required true
        variadic false
      end
      declaration :definition_property do
        scope :definition
        token :property
      end
      argument :definition_property_positional_name do
        declaration :definition_property
        token :name
        placement :positional
        format :symbol
        position 0
        required true
        variadic false
      end
      argument :definition_property_positional_type do
        provider :types
        declaration :definition_property
        token :type
        placement :positional
        format :symbol
        position 1
        required true
        variadic false
      end
      argument :definition_property_keyword_minimum do
        declaration :definition_property
        token :minimum
        placement :keyword
        format :number
        position 2
        required false
        variadic false
      end
      argument :definition_property_keyword_maximum do
        declaration :definition_property
        token :maximum
        placement :keyword
        format :number
        position 3
        required false
        variadic false
      end
      argument :definition_property_keyword_required do
        declaration :definition_property
        token :required
        placement :keyword
        format :boolean
        position 4
        required false
        variadic false
      end
      argument :definition_property_keyword_unit do
        declaration :definition_property
        token :unit
        placement :keyword
        format :literal
        position 5
        required false
        variadic false
      end
      argument :definition_property_keyword_catalog do
        provider :catalog_definitions
        declaration :definition_property
        token :catalog
        placement :keyword
        format :symbol
        position 6
        required false
        variadic false
      end
      declaration :definition_relationship do
        scope :definition
        token :relationship
      end
      argument :definition_relationship_positional_name do
        declaration :definition_relationship
        token :name
        placement :positional
        format :symbol
        position 0
        required true
        variadic false
      end
      argument :definition_relationship_keyword_target do
        provider :definitions
        declaration :definition_relationship
        token :target
        placement :keyword
        format :literal
        position 1
        required true
        variadic false
      end
      argument :definition_relationship_keyword_many do
        declaration :definition_relationship
        token :many
        placement :keyword
        format :boolean
        position 2
        required false
        variadic false
      end
      argument :definition_relationship_keyword_required do
        declaration :definition_relationship
        token :required
        placement :keyword
        format :boolean
        position 3
        required false
        variadic false
      end
      argument :definition_relationship_keyword_kind do
        provider :kinds
        declaration :definition_relationship
        token :kind
        placement :keyword
        format :symbol
        position 4
        required false
        variadic false
      end
      argument :definition_relationship_keyword_attributes do
        declaration :definition_relationship
        token :attributes
        placement :keyword
        format :hash
        position 5
        required false
        variadic false
      end
      argument :definition_relationship_keyword_semantic do
        provider :roles
        declaration :definition_relationship
        token :semantic
        placement :keyword
        format :symbol
        position 6
        required false
        variadic false
      end
      argument :definition_relationship_keyword_match do
        provider :match_modes
        declaration :definition_relationship
        token :match
        placement :keyword
        format :symbol
        position 7
        required false
        variadic false
      end
      argument :definition_relationship_keyword_concept do
        provider :concepts
        declaration :definition_relationship
        token :concept
        placement :keyword
        format :symbol
        position 8
        required false
        variadic false
      end
      declaration :definition_uses do
        scope :definition
        token :uses
      end
      argument :definition_uses_positional_name do
        declaration :definition_uses
        token :name
        placement :positional
        format :symbol
        position 0
        required true
        variadic false
      end
      argument :definition_uses_positional_concept do
        provider :concepts
        declaration :definition_uses
        token :concept
        placement :positional
        format :symbol
        position 1
        required true
        variadic false
      end
      declaration :definition_consumes do
        scope :definition
        token :consumes
      end
      argument :definition_consumes_positional_name do
        declaration :definition_consumes
        token :name
        placement :positional
        format :symbol
        position 0
        required true
        variadic false
      end
      argument :definition_consumes_positional_concept do
        provider :concepts
        declaration :definition_consumes
        token :concept
        placement :positional
        format :symbol
        position 1
        required true
        variadic false
      end
      declaration :definition_produces do
        scope :definition
        token :produces
      end
      argument :definition_produces_positional_name do
        declaration :definition_produces
        token :name
        placement :positional
        format :symbol
        position 0
        required true
        variadic false
      end
      argument :definition_produces_positional_concept do
        provider :concepts
        declaration :definition_produces
        token :concept
        placement :positional
        format :symbol
        position 1
        required true
        variadic false
      end
      declaration :definition_requires do
        scope :definition
        token :requires
      end
      argument :definition_requires_positional_name do
        declaration :definition_requires
        token :name
        placement :positional
        format :symbol
        position 0
        required true
        variadic false
      end
      argument :definition_requires_positional_concept do
        provider :concepts
        declaration :definition_requires
        token :concept
        placement :positional
        format :symbol
        position 1
        required true
        variadic false
      end
      declaration :definition_capability do
        scope :definition
        token :capability
      end
      argument :definition_capability_positional_name do
        declaration :definition_capability
        token :name
        placement :positional
        format :symbol
        position 0
        required true
        variadic false
      end
      argument :definition_capability_positional_concept do
        provider :concepts
        declaration :definition_capability
        token :concept
        placement :positional
        format :symbol
        position 1
        required true
        variadic false
      end
      declaration :definition_cost do
        scope :definition
        token :cost
      end
      argument :definition_cost_positional_name do
        declaration :definition_cost
        token :name
        placement :positional
        format :symbol
        position 0
        required true
        variadic false
      end
      argument :definition_cost_positional_concept do
        provider :concepts
        declaration :definition_cost
        token :concept
        placement :positional
        format :symbol
        position 1
        required true
        variadic false
      end
      declaration :definition_unlocks do
        scope :definition
        token :unlocks
      end
      argument :definition_unlocks_positional_name do
        declaration :definition_unlocks
        token :name
        placement :positional
        format :symbol
        position 0
        required true
        variadic false
      end
      argument :definition_unlocks_positional_concept do
        provider :concepts
        declaration :definition_unlocks
        token :concept
        placement :positional
        format :symbol
        position 1
        required true
        variadic false
      end
      declaration :definition_operation do
        scope :definition
        token :operation
      end
      argument :definition_operation_positional_name do
        declaration :definition_operation
        token :name
        placement :positional
        format :symbol
        position 0
        required true
        variadic false
      end
      argument :definition_operation_keyword_inputs do
        declaration :definition_operation
        token :inputs
        placement :keyword
        format :hash
        position 1
        required false
        variadic false
      end
      argument :definition_operation_keyword_outputs do
        declaration :definition_operation
        token :outputs
        placement :keyword
        format :hash
        position 2
        required false
        variadic false
      end
      declaration :projection_processes do
        scope :projection
        token :processes
      end
      argument :projection_processes_positional_value do
        provider :definitions
        declaration :projection_processes
        token :value
        placement :positional
        format :symbol
        position 0
        required true
        variadic true
      end
      declaration :projection_focus do
        scope :projection
        token :focus
      end
      argument :projection_focus_positional_value do
        provider :definitions
        declaration :projection_focus
        token :value
        placement :positional
        format :symbol
        position 0
        required true
        variadic true
      end
      declaration :projection_roles do
        scope :projection
        token :roles
      end
      argument :projection_roles_positional_value do
        provider :roles
        declaration :projection_roles
        token :value
        placement :positional
        format :symbol
        position 0
        required true
        variadic true
      end
      declaration :projection_peers do
        scope :projection
        token :peers
        child_scope :peers
      end
      declaration :peers_same do
        scope :peers
        token :same
      end
      argument :peers_same_positional_field do
        declaration :peers_same
        token :field
        placement :positional
        format :symbol
        position 0
        required true
        variadic true
      end
      declaration :grammar_declaration do
        scope :grammar
        token :declaration
        child_scope :declaration
      end
      argument :grammar_declaration_positional_type do
        provider :definitions
        declaration :grammar_declaration
        token :type
        placement :positional
        format :symbol
        position 0
        required true
        variadic false
      end
      declaration :grammar_native_record do
        scope :grammar
        token :native_record
      end
      argument :grammar_native_record_positional_type do
        declaration :grammar_native_record
        token :type
        placement :positional
        format :symbol
        position 0
        required true
        variadic false
      end
      argument :grammar_native_record_keyword_token do
        declaration :grammar_native_record
        token :token
        placement :keyword
        format :symbol
        position 1
        required false
        variadic false
      end
      argument :grammar_native_record_keyword_form do
        declaration :grammar_native_record
        token :form
        placement :keyword
        format :symbol
        position 2
        required false
        variadic false
      end
      argument :grammar_native_record_keyword_within do
        declaration :grammar_native_record
        token :within
        placement :keyword
        format :literal
        position 3
        required false
        variadic false
      end
      argument :grammar_native_record_keyword_receiver do
        declaration :grammar_native_record
        token :receiver
        placement :keyword
        format :literal
        position 4
        required false
        variadic false
      end
      argument :grammar_native_record_keyword_identity do
        declaration :grammar_native_record
        token :identity
        placement :keyword
        format :symbol
        position 5
        required false
        variadic false
      end
      argument :grammar_native_record_keyword_record_receiver do
        declaration :grammar_native_record
        token :record_receiver
        placement :keyword
        format :literal
        position 6
        required false
        variadic false
      end
      argument :grammar_native_record_keyword_positions do
        declaration :grammar_native_record
        token :positions
        placement :keyword
        format :literal
        position 7
        required false
        variadic false
      end
      declaration :grammar_native_field do
        scope :grammar
        token :native_field
      end
      argument :grammar_native_field_positional_type do
        declaration :grammar_native_field
        token :type
        placement :positional
        format :symbol
        position 0
        required true
        variadic false
      end
      argument :grammar_native_field_positional_field do
        declaration :grammar_native_field
        token :field
        placement :positional
        format :symbol
        position 1
        required true
        variadic false
      end
      argument :grammar_native_field_keyword_view do
        declaration :grammar_native_field
        token :view
        placement :keyword
        format :symbol
        position 2
        required false
        variadic false
      end
      argument :grammar_native_field_keyword_repeated do
        declaration :grammar_native_field
        token :repeated
        placement :keyword
        format :boolean
        position 3
        required false
        variadic false
      end
      argument :grammar_native_field_keyword_samples do
        declaration :grammar_native_field
        token :samples
        placement :keyword
        format :literal
        position 4
        required false
        variadic false
      end
      argument :grammar_native_field_keyword_calls do
        declaration :grammar_native_field
        token :calls
        placement :keyword
        format :literal
        position 5
        required false
        variadic false
      end
      declaration :grammar_native_analysis do
        scope :grammar
        token :native_analysis
      end
      argument :grammar_native_analysis_positional_name do
        declaration :grammar_native_analysis
        token :name
        placement :positional
        format :symbol
        position 0
        required true
        variadic false
      end
      argument :grammar_native_analysis_keyword_kind do
        declaration :grammar_native_analysis
        token :kind
        placement :keyword
        format :symbol
        position 1
        required true
        variadic false
      end
      argument :grammar_native_analysis_keyword_records do
        declaration :grammar_native_analysis
        token :records
        placement :keyword
        format :literal
        position 2
        required true
        variadic false
      end
      argument :grammar_native_analysis_keyword_fields do
        declaration :grammar_native_analysis
        token :fields
        placement :keyword
        format :hash
        position 3
        required true
        variadic false
      end
      argument :grammar_native_analysis_keyword_unit do
        declaration :grammar_native_analysis
        token :unit
        placement :keyword
        format :literal
        position 4
        required false
        variadic false
      end
      argument :grammar_native_analysis_keyword_samples do
        declaration :grammar_native_analysis
        token :samples
        placement :keyword
        format :literal
        position 5
        required false
        variadic false
      end
      argument :grammar_native_analysis_keyword_defaults do
        declaration :grammar_native_analysis
        token :defaults
        placement :keyword
        format :hash
        position 6
        required false
        variadic false
      end
      declaration :declaration_field do
        scope :declaration
        token :field
      end
      argument :declaration_field_positional_token do
        declaration :declaration_field
        token :token
        placement :positional
        format :symbol
        position 0
        required true
        variadic false
      end
      argument :declaration_field_keyword_into do
        provider :fields
        declaration :declaration_field
        token :into
        placement :keyword
        format :symbol
        position 1
        required true
        variadic false
      end
      declaration :declaration_entry do
        scope :declaration
        token :entry
        child_scope :entry
      end
      argument :declaration_entry_positional_token do
        declaration :declaration_entry
        token :token
        placement :positional
        format :symbol
        position 0
        required true
        variadic false
      end
      argument :declaration_entry_keyword_into do
        provider :relationships
        declaration :declaration_entry
        token :into
        placement :keyword
        format :symbol
        position 1
        required true
        variadic false
      end
      declaration :entry_target do
        scope :entry
        token :target
      end
      declaration :entry_attribute do
        scope :entry
        token :attribute
      end
      argument :entry_attribute_positional_name do
        declaration :entry_attribute
        token :name
        placement :positional
        format :symbol
        position 0
        required true
        variadic false
      end
      declaration :entry_keyword do
        scope :entry
        token :keyword
      end
      argument :entry_keyword_positional_name do
        declaration :entry_keyword
        token :name
        placement :positional
        format :symbol
        position 0
        required true
        variadic false
      end
      declaration :affordances_register do
        scope :affordances
        token :register
      end
      argument :affordances_register_positional_name do
        declaration :affordances_register
        token :name
        placement :positional
        format :symbol
        position 0
        required true
        variadic false
      end
      argument :affordances_register_keyword_semantic do
        provider :semantics
        declaration :affordances_register
        token :semantic
        placement :keyword
        format :symbol
        position 1
        required true
        variadic false
      end
      argument :affordances_register_keyword_provides do
        declaration :affordances_register
        token :provides
        placement :keyword
        format :literal
        position 2
        required true
        variadic false
      end
      declaration :workbench_view do
        scope :workbench
        token :view
        child_scope :view
      end
      argument :workbench_view_positional_name do
        declaration :workbench_view
        token :name
        placement :positional
        format :symbol
        position 0
        required true
        variadic false
      end
      argument :workbench_view_keyword_projection do
        provider :projections
        declaration :workbench_view
        token :projection
        placement :keyword
        format :symbol
        position 1
        required true
        variadic false
      end
      declaration :view_dependency_graph do
        scope :view
        token :dependency_graph
      end
      argument :view_dependency_graph_positional_name do
        declaration :view_dependency_graph
        token :name
        placement :positional
        format :symbol
        position 0
        required false
        variadic false
      end
      declaration :view_content_inspector do
        scope :view
        token :content_inspector
      end
      argument :view_content_inspector_positional_name do
        declaration :view_content_inspector
        token :name
        placement :positional
        format :symbol
        position 0
        required false
        variadic false
      end
      declaration :view_coverage_matrix do
        scope :view
        token :coverage_matrix
      end
      argument :view_coverage_matrix_positional_name do
        declaration :view_coverage_matrix
        token :name
        placement :positional
        format :symbol
        position 0
        required false
        variadic false
      end
      declaration :view_audit_panel do
        scope :view
        token :audit_panel
      end
      argument :view_audit_panel_positional_name do
        declaration :view_audit_panel
        token :name
        placement :positional
        format :symbol
        position 0
        required false
        variadic false
      end
      declaration :view_synchronize_selection do
        scope :view
        token :synchronize_selection
      end
      choice :integer do
        value :integer
      end
      choice :decimal do
        value :decimal
      end
      choice :string do
        value :string
      end
      choice :boolean do
        value :boolean
      end
      choice :symbol do
        value :symbol
      end
      choice :consumes do
        value :consumes
      end
      choice :requires do
        value :requires
      end
      choice :cost do
        value :cost
      end
      choice :capability do
        value :capability
      end
      choice :produces do
        value :produces
      end
      choice :unlocks do
        value :unlocks
      end
      choice :reference do
        value :reference
      end
      choice :membership do
        value :membership
      end
      choice :containment do
        value :containment
      end
      choice :connection do
        value :connection
      end
      choice :all do
        value :all
      end
      choice :any do
        value :any
      end
      choice_provider :types do
        literals [:integer, :decimal, :string, :boolean, :symbol]
        sources [:domain_semantic_type]
      end
      choice_provider :definitions do
        sources [:domain_definition, :domain_catalog]
      end
      choice_provider :concepts do
        sources [:vocabulary_semantic]
      end
      choice_provider :projections do
        sources [:domain_projection, :domain_dependency_view]
      end
      choice_provider :roles do
        literals [:consumes, :requires, :cost, :capability, :produces, :unlocks]
      end
      choice_provider :kinds do
        literals [:reference, :membership, :containment, :connection]
      end
      choice_provider :match_modes do
        literals [:all, :any]
      end
      choice_provider :semantics do
        literals [:consumes, :requires, :cost, :capability, :produces, :unlocks, :reference, :membership, :containment, :connection, :integer, :decimal, :string, :boolean, :symbol]
        sources [:vocabulary_semantic, :domain_semantic_type]
      end
      choice_provider :fields do
        sources [:definition_classification, :definition_property, :definition_relationship, :definition_uses, :definition_consumes, :definition_produces, :definition_requires, :definition_capability, :definition_cost, :definition_unlocks]
        binding_scope :grammar_declaration
        source_scope :domain_definition
      end
      choice_provider :relationships do
        sources [:definition_relationship, :definition_uses, :definition_consumes, :definition_produces, :definition_requires, :definition_capability, :definition_cost, :definition_unlocks]
        binding_scope :grammar_declaration
        source_scope :domain_definition
      end
      editor_surface :meta_editor do
        display "Meta-DSL editor"
      end
      editor_component :meta_root do
        surface :meta_editor
        position 0
        widget :layout
        binding :stack
        visible :always
      end
      editor_component :meta_inspect do
        surface :meta_editor
        parent :meta_root
        position 0
        widget :action
        binding :draft
        visible :always
        command :inspect
        display "Inspect current draft"
      end
      editor_component :meta_stale do
        surface :meta_editor
        parent :meta_root
        position 1
        widget :message
        binding :none
        visible :stale
        display "The source draft changed. Inspect it before applying structured edits."
      end
      editor_component :meta_body do
        surface :meta_editor
        parent :meta_root
        position 2
        widget :layout
        binding :stack
        visible :current
      end
      editor_component :meta_tree do
        surface :meta_editor
        parent :meta_body
        position 0
        widget :tree
        binding :tree
        visible :current
        command :select
        display "Workspace"
      end
      editor_component :meta_detail do
        surface :meta_editor
        parent :meta_body
        position 1
        widget :layout
        binding :detail
        visible :current
      end
      editor_component :meta_summary do
        surface :meta_editor
        parent :meta_detail
        position 0
        widget :summary
        binding :selection
        visible :selected
      end
      editor_component :meta_replace do
        surface :meta_editor
        parent :meta_detail
        position 1
        widget :form
        binding :selection
        visible :selected
        command :replace
        display "Apply to draft"
      end
      editor_component :meta_remove do
        surface :meta_editor
        parent :meta_detail
        position 2
        widget :action
        binding :selection
        visible :selected
        command :remove
        display "Remove declaration"
        confirmation "Remove this declaration and its children from the draft?"
      end
      editor_component :meta_insert do
        surface :meta_editor
        parent :meta_detail
        position 3
        widget :picker
        binding :children
        visible :can_insert
        command :insert
        display "Add declaration"
        submit "Insert declaration"
      end
      context :surface do
        display "Project design surface"
      end
      context :layout do
        display "Editor layout"
      end
      declaration :view_surface do
        scope :view
        token :surface
        child_scope :surface
      end
      declaration :surface_layout do
        scope :surface
        token :layout
        child_scope :layout
      end
      argument :surface_layout_positional_name do
        declaration :surface_layout
        token :name
        placement :positional
        format :symbol
        position 0
        required true
        variadic false
      end
      argument :surface_layout_keyword_binding do
        declaration :surface_layout
        token :binding
        placement :keyword
        format :symbol
        position 1
        required false
        variadic false
        provider :layout_bindings
      end
      argument :surface_layout_keyword_visible do
        declaration :surface_layout
        token :visible
        placement :keyword
        format :symbol
        position 2
        required false
        variadic false
        provider :project_visibility
      end
      argument :surface_layout_keyword_display do
        declaration :surface_layout
        token :display
        placement :keyword
        format :literal
        position 3
        required false
        variadic false
      end
      declaration :layout_layout do
        scope :layout
        token :layout
        child_scope :layout
      end
      argument :layout_layout_positional_name do
        declaration :layout_layout
        token :name
        placement :positional
        format :symbol
        position 0
        required true
        variadic false
      end
      argument :layout_layout_keyword_binding do
        declaration :layout_layout
        token :binding
        placement :keyword
        format :symbol
        position 1
        required false
        variadic false
        provider :layout_bindings
      end
      argument :layout_layout_keyword_visible do
        declaration :layout_layout
        token :visible
        placement :keyword
        format :symbol
        position 2
        required false
        variadic false
        provider :project_visibility
      end
      argument :layout_layout_keyword_display do
        declaration :layout_layout
        token :display
        placement :keyword
        format :literal
        position 3
        required false
        variadic false
      end
      declaration :layout_component do
        scope :layout
        token :component
      end
      argument :layout_component_positional_name do
        declaration :layout_component
        token :name
        placement :positional
        format :symbol
        position 0
        required true
        variadic false
      end
      argument :layout_component_keyword_widget do
        declaration :layout_component
        token :widget
        placement :keyword
        format :symbol
        position 1
        required true
        variadic false
        provider :project_widgets
      end
      argument :layout_component_keyword_binding do
        declaration :layout_component
        token :binding
        placement :keyword
        format :symbol
        position 2
        required true
        variadic false
        provider :project_bindings
      end
      argument :layout_component_keyword_command do
        declaration :layout_component
        token :command
        placement :keyword
        format :symbol
        position 3
        required false
        variadic false
        provider :project_commands
      end
      argument :layout_component_keyword_visible do
        declaration :layout_component
        token :visible
        placement :keyword
        format :symbol
        position 4
        required false
        variadic false
        provider :project_visibility
      end
      argument :layout_component_keyword_display do
        declaration :layout_component
        token :display
        placement :keyword
        format :literal
        position 5
        required false
        variadic false
      end
      argument :layout_component_keyword_definition do
        declaration :layout_component
        token :definition
        placement :keyword
        format :symbol
        position 6
        required false
        variadic false
        provider :definitions
      end
      choice :stack do
        value :stack
      end
      choice :detail do
        value :detail
      end
      choice :columns do
        value :columns
      end
      choice :tabs do
        value :tabs
      end
      choice :navigation do
        value :navigation
      end
      choice_provider :layout_bindings do
        literals [:stack, :detail, :columns, :tabs, :navigation]
      end
      choice :always do
        value :always
      end
      choice :current do
        value :current
      end
      choice :stale do
        value :stale
      end
      choice :selected do
        value :selected
      end
      choice_provider :project_visibility do
        literals [:always, :current, :stale, :selected]
      end
      choice :message do
        value :message
      end
      choice :record_list do
        value :record_list
      end
      choice :record_create do
        value :record_create
      end
      choice :record_inspector do
        value :record_inspector
      end
      choice :record_properties do
        value :record_properties
      end
      choice :record_relationships do
        value :record_relationships
      end
      choice :record_progression do
        value :record_progression
      end
      choice :dependency_graph do
        value :dependency_graph
      end
      choice :coverage_matrix do
        value :coverage_matrix
      end
      choice :audit_panel do
        value :audit_panel
      end
      choice :starting_resources do
        value :starting_resources
      end
      choice_provider :project_widgets do
        literals [:message, :record_list, :record_create, :record_inspector, :record_properties, :record_relationships, :record_progression, :dependency_graph, :coverage_matrix, :audit_panel, :starting_resources, :catalog_editor, :query_table, :query_count, :query_groups, :query_summary, :query_compare, :production_plan, :production_pacing, :query_sweep, :classification_matrix]
      end
      choice :none do
        value :none
      end
      choice :records do
        value :records
      end
      choice :definitions do
        value :definitions
      end
      choice :record do
        value :record
      end
      choice :graph do
        value :graph
      end
      choice :coverage do
        value :coverage
      end
      choice :audit do
        value :audit
      end
      choice :seeds do
        value :seeds
      end
      choice_provider :project_bindings do
        literals [:none, :records, :definitions, :record, :graph, :coverage, :audit, :seeds, :catalogs, :query, :plan]
      end
      choice :select do
        value :select
      end
      choice :create do
        value :create
      end
      choice :edit_record do
        value :edit_record
      end
      choice :edit_properties do
        value :edit_properties
      end
      choice :edit_relationships do
        value :edit_relationships
      end
      choice :change_seeds do
        value :change_seeds
      end
      choice_provider :project_commands do
        literals [:select, :create, :edit_record, :edit_properties, :edit_relationships, :change_seeds, :edit_catalogs]
      end
      choice :catalog_editor do
        value :catalog_editor
      end
      choice :catalogs do
        value :catalogs
      end
      choice :edit_catalogs do
        value :edit_catalogs
      end
      context :query do
        display "Derived query"
      end
      declaration :view_query do
        scope :view
        token :query
        child_scope :query
      end
      argument :view_query_positional_name do
        declaration :view_query
        token :name
        placement :positional
        format :symbol
        position 0
        required true
        variadic false
      end
      argument :view_query_keyword_from do
        declaration :view_query
        token :from
        placement :keyword
        format :symbol
        position 1
        required false
        variadic false
        provider :definitions
      end
      argument :view_query_keyword_based_on do
        declaration :view_query
        token :based_on
        placement :keyword
        format :symbol
        position 2
        required false
        variadic false
        provider :view_queries
      end
      declaration :query_where do
        scope :query
        token :where
      end
      argument :query_where_positional_field do
        declaration :query_where
        token :field
        placement :positional
        format :symbol
        position 0
        required true
        variadic false
        provider :query_fields
      end
      argument :query_where_positional_operator do
        declaration :query_where
        token :operator
        placement :positional
        format :symbol
        position 1
        required true
        variadic false
        provider :query_operators
      end
      argument :query_where_positional_value do
        declaration :query_where
        token :value
        placement :positional
        format :literal
        position 2
        required false
        variadic false
      end
      declaration :query_where_metric do
        scope :query
        token :where_metric
      end
      argument :query_where_metric_positional_field do
        declaration :query_where_metric
        token :field
        placement :positional
        format :symbol
        position 0
        required true
        variadic false
        provider :query_metrics
      end
      argument :query_where_metric_positional_operator do
        declaration :query_where_metric
        token :operator
        placement :positional
        format :symbol
        position 1
        required true
        variadic false
        provider :query_operators
      end
      argument :query_where_metric_positional_value do
        declaration :query_where_metric
        token :value
        placement :positional
        format :literal
        position 2
        required false
        variadic false
      end
      declaration :query_audit do
        scope :query
        token :audit
      end
      argument :query_audit_positional_flag do
        declaration :query_audit
        token :flag
        placement :positional
        format :symbol
        position 0
        required true
        variadic false
        provider :query_audits
      end
      declaration :query_column do
        scope :query
        token :column
      end
      argument :query_column_positional_field do
        declaration :query_column
        token :field
        placement :positional
        format :symbol
        position 0
        required true
        variadic false
        provider :query_fields
      end
      argument :query_column_keyword_label do
        declaration :query_column
        token :label
        placement :keyword
        format :literal
        position 1
        required false
        variadic false
      end
      declaration :query_metric do
        scope :query
        token :metric
      end
      argument :query_metric_positional_field do
        declaration :query_metric
        token :field
        placement :positional
        format :symbol
        position 0
        required true
        variadic false
        provider :query_metrics
      end
      argument :query_metric_keyword_label do
        declaration :query_metric
        token :label
        placement :keyword
        format :literal
        position 1
        required false
        variadic false
      end
      declaration :query_order_by do
        scope :query
        token :order_by
      end
      argument :query_order_by_positional_field do
        declaration :query_order_by
        token :field
        placement :positional
        format :symbol
        position 0
        required true
        variadic false
        provider :query_order_fields
      end
      argument :query_order_by_keyword_direction do
        declaration :query_order_by
        token :direction
        placement :keyword
        format :symbol
        position 1
        required false
        variadic false
        provider :query_directions
      end
      argument :query_order_by_keyword_metric do
        declaration :query_order_by
        token :metric
        placement :keyword
        format :boolean
        position 2
        required false
        variadic false
      end
      declaration :query_group_by do
        scope :query
        token :group_by
      end
      argument :query_group_by_positional_field do
        declaration :query_group_by
        token :field
        placement :positional
        format :symbol
        position 0
        required true
        variadic false
        provider :query_fields
      end
      argument :layout_component_keyword_query do
        declaration :layout_component
        token :query
        placement :keyword
        format :symbol
        position 7
        required false
        variadic false
        provider :view_queries
      end
      choice :query_table do
        value :query_table
      end
      choice :query_count do
        value :query_count
      end
      choice :query_groups do
        value :query_groups
      end
      choice :query do
        value :query
      end
      choice :incoming do
        value :incoming
      end
      choice :outgoing do
        value :outgoing
      end
      choice :upstream do
        value :upstream
      end
      choice :downstream do
        value :downstream
      end
      choice :unconnected_peers do
        value :unconnected_peers
      end
      choice :progression_state do
        value :progression_state
      end
      choice :blocked_requirements do
        value :blocked_requirements
      end
      choice :producer_count do
        value :producer_count
      end
      choice :eq do
        value :eq
      end
      choice :ne do
        value :ne
      end
      choice :lt do
        value :lt
      end
      choice :lte do
        value :lte
      end
      choice :gt do
        value :gt
      end
      choice :gte do
        value :gte
      end
      choice :contains do
        value :contains
      end
      choice :present do
        value :present
      end
      choice :missing do
        value :missing
      end
      choice :reachable do
        value :reachable
      end
      choice :unreachable do
        value :unreachable
      end
      choice :missing_producers do
        value :missing_producers
      end
      choice :unused_products do
        value :unused_products
      end
      choice :unconnected do
        value :unconnected
      end
      choice :blocked_processes do
        value :blocked_processes
      end
      choice :blocked_cycles do
        value :blocked_cycles
      end
      choice :asc do
        value :asc
      end
      choice :desc do
        value :desc
      end
      choice_provider :query_metrics do
        literals [:incoming, :outgoing, :upstream, :downstream, :unconnected_peers, :progression_state, :blocked_requirements, :producer_count]
      end
      choice_provider :query_operators do
        literals [:eq, :ne, :lt, :lte, :gt, :gte, :contains, :present, :missing]
      end
      choice_provider :query_audits do
        literals [:reachable, :unreachable, :missing_producers, :unused_products, :unconnected, :blocked_processes, :blocked_cycles]
      end
      choice_provider :query_directions do
        literals [:asc, :desc]
      end
      choice_provider :view_queries do
        sources [:view_query]
        binding_scope :workbench_view
        source_scope :workbench_view
      end
      choice_provider :query_fields do
        includes [:query_calculations]
        sources [:definition_property, :definition_classification]
        binding_scope :view_query
        source_scope :domain_definition
        binding_keyword :from
        follow_keyword :based_on
        follow_scope :workbench_view
      end
      choice_provider :query_order_fields do
        includes [:query_calculations]
        sources [:definition_property, :definition_classification]
        binding_scope :view_query
        source_scope :domain_definition
        binding_keyword :from
        follow_keyword :based_on
        follow_scope :workbench_view
        literals [:incoming, :outgoing, :upstream, :downstream, :unconnected_peers, :progression_state, :blocked_requirements, :producer_count]
      end
      declaration :query_calculate do
        scope :query
        token :calculate
      end
      argument :query_calculate_positional_name do
        declaration :query_calculate
        token :name
        placement :positional
        format :symbol
        position 0
        required true
        variadic false
      end
      argument :query_calculate_positional_expression do
        declaration :query_calculate
        token :expression
        placement :positional
        format :expression
        position 1
        required true
        variadic false
        provider :expression_operators
      end
      declaration :query_aggregate do
        scope :query
        token :aggregate
      end
      argument :query_aggregate_positional_name do
        declaration :query_aggregate
        token :name
        placement :positional
        format :symbol
        position 0
        required true
        variadic false
      end
      argument :query_aggregate_positional_operator do
        declaration :query_aggregate
        token :operator
        placement :positional
        format :symbol
        position 1
        required true
        variadic false
        provider :aggregate_operators
      end
      argument :query_aggregate_positional_field do
        declaration :query_aggregate
        token :field
        placement :positional
        format :symbol
        position 2
        required true
        variadic false
        provider :query_order_fields
      end
      argument :query_aggregate_keyword_label do
        declaration :query_aggregate
        token :label
        placement :keyword
        format :literal
        position 3
        required false
        variadic false
      end
      argument :query_aggregate_keyword_metric do
        declaration :query_aggregate
        token :metric
        placement :keyword
        format :boolean
        position 4
        required false
        variadic false
      end
      choice :query_summary do
        value :query_summary
      end
      choice :field do
        value :field
      end
      choice :edge do
        value :edge
      end
      choice :metric do
        value :metric
      end
      choice :calc do
        value :calc
      end
      choice :related do
        value :related
      end
      choice :add do
        value :add
      end
      choice :subtract do
        value :subtract
      end
      choice :multiply do
        value :multiply
      end
      choice :divide do
        value :divide
      end
      choice :coalesce do
        value :coalesce
      end
      choice :sum do
        value :sum
      end
      choice :product do
        value :product
      end
      choice :mean do
        value :mean
      end
      choice :minimum do
        value :minimum
      end
      choice :maximum do
        value :maximum
      end
      choice :count do
        value :count
      end
      choice :count_present do
        value :count_present
      end
      choice_provider :expression_operators do
        literals [:field, :edge, :metric, :calc, :param, :catalog, :related, :add, :subtract, :multiply, :divide, :coalesce, :sum, :product, :mean, :minimum, :maximum, :count, :count_present]
      end
      choice_provider :aggregate_operators do
        literals [:sum, :product, :mean, :minimum, :maximum, :count, :count_present]
      end
      choice_provider :query_calculations do
        sources [:query_calculate]
        binding_scope :view_query
        source_scope :view_query
        follow_keyword :based_on
        follow_scope :workbench_view
        follow_all true
      end
      declaration :view_parameter do
        scope :view
        token :parameter
      end
      argument :view_parameter_positional_name do
        declaration :view_parameter
        token :name
        placement :positional
        format :symbol
        position 0
        required true
        variadic false
      end
      argument :view_parameter_positional_type do
        declaration :view_parameter
        token :type
        placement :positional
        format :symbol
        position 1
        required true
        variadic false
        provider :types
      end
      argument :view_parameter_keyword_default do
        declaration :view_parameter
        token :default
        placement :keyword
        format :literal
        position 2
        required true
        variadic false
      end
      argument :view_parameter_keyword_minimum do
        declaration :view_parameter
        token :minimum
        placement :keyword
        format :number
        position 3
        required false
        variadic false
      end
      argument :view_parameter_keyword_maximum do
        declaration :view_parameter
        token :maximum
        placement :keyword
        format :number
        position 4
        required false
        variadic false
      end
      declaration :view_scenario do
        scope :view
        token :scenario
      end
      argument :view_scenario_positional_name do
        declaration :view_scenario
        token :name
        placement :positional
        format :symbol
        position 0
        required true
        variadic false
      end
      argument :view_scenario_keyword_values do
        declaration :view_scenario
        token :values
        placement :keyword
        format :hash
        position 1
        required true
        variadic false
      end
      declaration :query_compare_scenarios do
        scope :query
        token :compare_scenarios
      end
      choice :param do
        value :param
      end
      choice :query_compare do
        value :query_compare
      end
      context :plan do
        display "Production plan"
      end
      declaration :view_plan do
        scope :view
        token :plan
        child_scope :plan
      end
      argument :view_plan_positional_name do
        declaration :view_plan
        token :name
        placement :positional
        format :symbol
        position 0
        required true
        variadic false
      end
      argument :view_plan_keyword_target do
        declaration :view_plan
        token :target
        placement :keyword
        format :literal
        position 1
        required true
        variadic false
      end
      argument :view_plan_keyword_quantity do
        declaration :view_plan
        token :quantity
        placement :keyword
        format :number
        position 2
        required true
        variadic false
      end
      argument :view_plan_keyword_quantity_attribute do
        declaration :view_plan
        token :quantity_attribute
        placement :keyword
        format :symbol
        position 3
        required false
        variadic false
      end
      argument :view_plan_keyword_duration_field do
        declaration :view_plan
        token :duration_field
        placement :keyword
        format :symbol
        position 4
        required false
        variadic false
      end
      argument :view_plan_keyword_value_field do
        declaration :view_plan
        token :value_field
        placement :keyword
        format :symbol
        position 5
        required false
        variadic false
      end
      argument :view_plan_keyword_acquisition_field do
        declaration :view_plan
        token :acquisition_field
        placement :keyword
        format :symbol
        position 6
        required false
        variadic false
      end
      argument :view_plan_keyword_capacity_field do
        declaration :view_plan
        token :capacity_field
        placement :keyword
        format :symbol
        position 7
        required false
        variadic false
      end
      choice :production_pacing do
        value :production_pacing
      end
      declaration :plan_recipe do
        scope :plan
        token :recipe
      end
      argument :plan_recipe_positional_target do
        declaration :plan_recipe
        token :target
        placement :positional
        format :literal
        position 0
        required true
        variadic false
      end
      argument :plan_recipe_keyword_using do
        declaration :plan_recipe
        token :using
        placement :keyword
        format :literal
        position 1
        required true
        variadic false
      end
      declaration :plan_external do
        scope :plan
        token :external
      end
      argument :plan_external_positional_target do
        declaration :plan_external
        token :target
        placement :positional
        format :literal
        position 0
        required true
        variadic false
      end
      argument :layout_component_keyword_plan do
        declaration :layout_component
        token :plan
        placement :keyword
        format :symbol
        position 8
        required false
        variadic false
        provider :view_plans
      end
      choice_provider :view_plans do
        sources [:view_plan]
        binding_scope :workbench_view
        source_scope :workbench_view
      end
      choice :production_plan do
        value :production_plan
      end
      choice :plan do
        value :plan
      end
      declaration :view_sweep do
        scope :view
        token :sweep
      end
      argument :view_sweep_positional_name do
        declaration :view_sweep
        token :name
        placement :positional
        format :symbol
        position 0
        required true
        variadic false
      end
      argument :view_sweep_keyword_parameter do
        declaration :view_sweep
        token :parameter
        placement :keyword
        format :symbol
        position 1
        required true
        variadic false
        provider :view_parameters
      end
      argument :view_sweep_keyword_values do
        declaration :view_sweep
        token :values
        placement :keyword
        format :literal
        position 2
        required true
        variadic false
      end
      argument :view_sweep_keyword_based_on do
        declaration :view_sweep
        token :based_on
        placement :keyword
        format :symbol
        position 3
        required false
        variadic false
        provider :view_scenarios
      end
      declaration :query_compare_sweep do
        scope :query
        token :compare_sweep
      end
      argument :query_compare_sweep_positional_name do
        declaration :query_compare_sweep
        token :name
        placement :positional
        format :symbol
        position 0
        required true
        variadic false
        provider :view_sweeps
      end
      choice_provider :view_parameters do
        sources [:view_parameter]
        binding_scope :workbench_view
        source_scope :workbench_view
      end
      choice_provider :view_scenarios do
        sources [:view_scenario]
        binding_scope :workbench_view
        source_scope :workbench_view
        literals [:baseline]
      end
      choice_provider :view_sweeps do
        sources [:view_sweep]
        binding_scope :workbench_view
        source_scope :workbench_view
      end
      choice :baseline do
        value :baseline
      end
      choice :query_sweep do
        value :query_sweep
      end
      context :catalog do
        display "Classification catalog"
      end
      declaration :domain_catalog do
        scope :domain
        token :catalog
        child_scope :catalog
      end
      argument :domain_catalog_positional_name do
        declaration :domain_catalog
        token :name
        placement :positional
        format :symbol
        position 0
        required true
        variadic false
      end
      declaration :catalog_property do
        scope :catalog
        token :property
      end
      argument :catalog_property_positional_name do
        declaration :catalog_property
        token :name
        placement :positional
        format :symbol
        position 0
        required true
        variadic false
      end
      argument :catalog_property_positional_type do
        declaration :catalog_property
        token :type
        placement :positional
        format :symbol
        position 1
        required true
        variadic false
        provider :types
      end
      argument :catalog_property_keyword_minimum do
        declaration :catalog_property
        token :minimum
        placement :keyword
        format :number
        position 2
        required false
        variadic false
      end
      argument :catalog_property_keyword_maximum do
        declaration :catalog_property
        token :maximum
        placement :keyword
        format :number
        position 3
        required false
        variadic false
      end
      argument :catalog_property_keyword_required do
        declaration :catalog_property
        token :required
        placement :keyword
        format :boolean
        position 4
        required false
        variadic false
      end
      argument :catalog_property_keyword_unit do
        declaration :catalog_property
        token :unit
        placement :keyword
        format :literal
        position 5
        required false
        variadic false
      end
      declaration :definition_classification do
        scope :definition
        token :classification
      end
      argument :definition_classification_positional_name do
        declaration :definition_classification
        token :name
        placement :positional
        format :symbol
        position 0
        required true
        variadic false
      end
      argument :definition_classification_keyword_catalog do
        declaration :definition_classification
        token :catalog
        placement :keyword
        format :symbol
        position 1
        required false
        variadic false
        provider :catalog_definitions
      end
      argument :definition_classification_keyword_required do
        declaration :definition_classification
        token :required
        placement :keyword
        format :boolean
        position 2
        required false
        variadic false
      end
      choice_provider :catalog_definitions do
        sources [:domain_catalog]
      end
      choice :catalog do
        value :catalog
      end
      declaration :query_matrix do
        scope :query
        token :matrix
      end
      argument :query_matrix_positional_rows do
        declaration :query_matrix
        token :rows
        placement :positional
        format :symbol
        position 0
        required true
        variadic false
        provider :query_classifications
      end
      argument :query_matrix_positional_columns do
        declaration :query_matrix
        token :columns
        placement :positional
        format :symbol
        position 1
        required true
        variadic false
        provider :query_classifications
      end
      argument :query_matrix_keyword_row_values do
        declaration :query_matrix
        token :row_values
        placement :keyword
        format :literal
        position 2
        required false
        variadic false
      end
      argument :query_matrix_keyword_column_values do
        declaration :query_matrix
        token :column_values
        placement :keyword
        format :literal
        position 3
        required false
        variadic false
      end
      declaration :query_expect_cells do
        scope :query
        token :expect_cells
      end
      argument :query_expect_cells_positional_row do
        declaration :query_expect_cells
        token :row
        placement :positional
        format :symbol
        position 0
        required true
        variadic false
      end
      argument :query_expect_cells_positional_columns do
        declaration :query_expect_cells
        token :columns
        placement :positional
        format :literal
        position 1
        required true
        variadic false
      end
      declaration :query_exclude_cells do
        scope :query
        token :exclude_cells
      end
      argument :query_exclude_cells_positional_row do
        declaration :query_exclude_cells
        token :row
        placement :positional
        format :symbol
        position 0
        required true
        variadic false
      end
      argument :query_exclude_cells_positional_columns do
        declaration :query_exclude_cells
        token :columns
        placement :positional
        format :literal
        position 1
        required true
        variadic false
      end
      choice :classification_matrix do
        value :classification_matrix
      end
      choice_provider :query_classifications do
        sources [:definition_classification]
        binding_scope :view_query
        source_scope :domain_definition
        binding_keyword :from
        follow_keyword :based_on
        follow_scope :workbench_view
      end
    DSL

    FORMATS = %i[symbol boolean number literal hash expression].freeze

    def self.document
      @document ||= begin
        contract = MetaSource.new(CONTRACT_SOURCE)
        Source.new(contract.domain, DESCRIPTION_SOURCE, grammar: contract.grammar)
      end
    end

    def self.catalog
      @catalog ||= project(document)
    end

    def self.project(document)
      records = document.workspace.records
      contexts = records.filter_map do |(type, id), fields|
        [id, {display: fields[:display], declarations: {}}] if type == :context
      end.to_h
      declarations = records.filter_map do |(type, id), fields|
        [id, {context: fields.fetch(:scope), token: fields.fetch(:token)}] if type == :declaration
      end.to_h
      providers = records.filter_map do |(type, id), fields|
        next unless type == :choice_provider
        binding = fields[:binding_scope]
        source = fields[:source_scope]
        raise Invalid, "Choice provider scopes must be paired" unless binding.nil? == source.nil?
        keyword, follow, container = fields.values_at(:binding_keyword, :follow_keyword, :follow_scope)
        follow_all = fields.fetch(:follow_all, false)
        if (keyword && !binding) || (follow.nil? != container.nil?) || (follow && !keyword && !follow_all) ||
           (follow_all && (!follow || keyword || binding != source || !binding))
          raise Invalid, "Invalid choice provider keyword binding"
        end
        selectors = fields.fetch(:sources, []).map { |ref| declarations.fetch(ref) }
        literals = fields.fetch(:literals, []).map { |ref| records.fetch([:choice, ref]).fetch(:value) }
        [id, {sources: selectors, literals: literals, binding_scope: binding && declarations.fetch(binding),
              source_scope: source && declarations.fetch(source), binding_keyword: keyword, follow_keyword: follow,
              follow_scope: container && declarations.fetch(container), follow_all: follow_all, includes: fields.fetch(:includes, [])}]
      end.to_h
      visited = {}
      visiting = {}
      check_provider = lambda do |id|
        return if visited[id]
        raise Invalid, "Cyclic choice provider inclusion" if visiting[id]
        visiting[id] = true
        providers.fetch(id)[:includes].each { |ref| check_provider.call(ref) }
        visiting.delete(id)
        visited[id] = true
      end
      providers.each_key { |id| check_provider.call(id) }
      arguments = records.filter_map do |(type, _), fields|
        fields if type == :argument
      end.group_by { |fields| fields[:declaration] }
      records.each do |(type, id), fields|
        next unless type == :declaration
        scope = contexts.fetch(fields[:scope]).fetch(:declarations)
        token = fields.fetch(:token)
        raise Invalid, "Duplicate language declaration" if scope.key?(token)
        slots = arguments.fetch(id, []).sort_by { |arg| arg[:position] }
        unless slots.map { |arg| arg[:position] } == (0...slots.size).to_a
          raise Invalid, "Noncontiguous language argument positions"
        end
        unless slots.all? { |arg| FORMATS.include?(arg[:format]) && %i[positional keyword].include?(arg[:placement]) }
          raise Invalid, "Unknown language argument format or placement"
        end
        positional = slots.select { |arg| arg[:placement] == :positional }
        keywords = slots.select { |arg| arg[:placement] == :keyword }
        unless positional[0...-1].none? { |arg| arg[:variadic] } && keywords.none? { |arg| arg[:variadic] } &&
               keywords.map { |arg| arg[:token] }.uniq.size == keywords.size
          raise Invalid, "Invalid language argument cardinality"
        end
        scope[token] = {token: token, child: fields[:child_scope],
          positional: positional.map { |arg| arg.slice(:token, :format, :required, :variadic, :provider) },
          keywords: keywords.map { |arg| arg.slice(:token, :format, :required, :provider) }}
      end
      expected = MetaSource::RULES.merge(root: MetaSource::ROOT.to_h { |name| [name, name] })
      actual = contexts.transform_values do |context|
        context[:declarations].transform_values { |declaration| declaration[:child] }
      end
      raise Invalid, "Meta-language description differs from compiler kernel" unless actual == expected
      surfaces = EditorComposition.project(records)
      raise Invalid, "Missing meta editor surface" unless surfaces.key?(:meta_editor)
      Crucible.freeze_tree({version: 1, contexts: contexts, choice_providers: providers, surfaces: surfaces})
    end
  end
end
