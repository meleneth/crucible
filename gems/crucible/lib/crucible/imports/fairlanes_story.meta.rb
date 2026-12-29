domain :fairlanes_story do
  definition :story_event do
    property :handled, :boolean, required: false
  end
  definition :objective do
    property :title, :string, required: false
    property :description, :string, required: false
    property :revealed_by, :symbol, required: false
    property :completed_by, :symbol, required: false
  end
  definition :dialogue do
    property :location, :symbol, required: false
    property :npc, :string, required: false
    property :start, :symbol, required: false
  end
  definition :origin_auto_regression do
    property :seed, :integer, required: false
    property :clears, :integer, required: false
  end
  definition :autoplay_route do
  end
  projection :design do
    processes :objective, :dialogue, :origin_auto_regression, :autoplay_route
    focus :story_event
  end
end

grammar do
  native_record :story_event
  native_record :objective
  native_record :dialogue
  native_record :origin_auto_regression
  native_record :autoplay_route
  native_field :dialogue, :nodes, view: :dialogue
  native_field :autoplay_route, :steps
  native_field :origin_auto_regression, :expected_decisions
end

workbench :fairlanes_story do
  view :design, projection: :design do
    content_inspector
    surface do
      layout :workspace, binding: :navigation, display: "Browse sections" do
        layout :autoplay_route_editor, binding: :columns, display: "Autoplay route" do
          component :autoplay_route_list, widget: :record_list, binding: :records, command: :select, definition: :autoplay_route, display: "Autoplay route declarations"
          component :autoplay_route_fields, widget: :record_properties, binding: :record, command: :edit_properties, definition: :autoplay_route, display: "Source fields"
        end
        layout :story_event_editor, binding: :columns, display: "Story event" do
          component :story_event_list, widget: :record_list, binding: :records, command: :select, definition: :story_event, display: "Story event declarations"
          component :story_event_fields, widget: :record_properties, binding: :record, command: :edit_properties, definition: :story_event, display: "Editable literals"
        end
        layout :objective_editor, binding: :columns, display: "Objective" do
          component :objective_list, widget: :record_list, binding: :records, command: :select, definition: :objective, display: "Objective declarations"
          component :objective_fields, widget: :record_properties, binding: :record, command: :edit_properties, definition: :objective, display: "Editable literals"
        end
        layout :dialogue_editor, binding: :columns, display: "Dialogue" do
          component :dialogue_list, widget: :record_list, binding: :records, command: :select, definition: :dialogue, display: "Dialogue declarations"
          component :dialogue_fields, widget: :record_properties, binding: :record, command: :edit_properties, definition: :dialogue, display: "Editable literals"
        end
        layout :origin_auto_regression_editor, binding: :columns, display: "Origin auto regression" do
          component :origin_auto_regression_list, widget: :record_list, binding: :records, command: :select, definition: :origin_auto_regression, display: "Origin auto regression declarations"
          component :origin_auto_regression_fields, widget: :record_properties, binding: :record, command: :edit_properties, definition: :origin_auto_regression, display: "Editable literals"
        end
      end
    end
  end
end
