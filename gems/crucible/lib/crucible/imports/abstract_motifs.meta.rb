domain :abstract_motifs do
  definition :canvas do
    property :width, :integer, required: false
    property :height, :integer, required: false
    property :seed, :integer, required: false
    property :background, :symbol, required: false
  end
  definition :palette do
    property :paper, :string, required: false
    property :ink, :string, required: false
    property :sun, :string, required: false
    property :lavender, :string, required: false
    property :berry, :string, required: false
    property :blush, :string, required: false
    property :butter, :string, required: false
  end
  definition :style do
  end
  definition :motif do
    property :extent, :decimal, required: false
    property :style, :symbol, required: false
  end
  definition :radial_zones do
    property :outer, :decimal, required: false
    property :bricks, :decimal, required: false
    property :fringe, :decimal, required: false
  end
  definition :layer do
    property :color, :symbol, required: false
  end
  definition :colony do
    property :motif, :symbol, required: false
    property :count, :integer, required: false
    property :seed, :integer, required: false
    property :spacing, :decimal, required: false
    property :drift, :decimal, required: false
    property :margin, :decimal, required: false
  end
  definition :stamp do
    property :motif, :symbol, required: false
    property :seed, :integer, required: false
  end
  definition :rays do
    property :count, :integer, required: false
    property :jitter, :decimal, required: false
    property :color, :symbol, required: false
  end
  definition :arcs do
    property :count, :integer, required: false
    property :separated, :boolean, required: false
    property :color, :symbol, required: false
  end
  definition :center do
    property :color, :symbol, required: false
  end
  definition :petals do
    property :count, :integer, required: false
    property :color, :symbol, required: false
  end
  definition :confetti do
    property :count, :integer, required: false
    property :clearance, :decimal, required: false
    property :color, :symbol, required: false
  end
  definition :capsules do
    property :count, :integer, required: false
    property :jitter, :decimal, required: false
    property :color, :symbol, required: false
  end
  definition :spokes do
    property :count, :integer, required: false
    property :jitter, :decimal, required: false
    property :color, :symbol, required: false
  end
  projection :design do
    processes :rays, :arcs, :center, :petals, :confetti, :capsules, :spokes
    focus :canvas, :palette, :style, :motif, :radial_zones, :layer, :colony, :stamp
  end
end

grammar do
  native_record :canvas, identity: :singleton, record_receiver: "Ornament", positions: [:width, :height]
  native_record :palette, within: :canvas, receiver: "Ornament", identity: :singleton
  native_record :style, form: :block, within: :canvas, receiver: "Ornament"
  native_field :style, :asymmetry
  native_field :style, :wobble
  native_field :style, :roughness
  native_field :style, :pressure
  native_field :style, :echo
  native_record :motif, within: :canvas, receiver: "Ornament"
  native_record :radial_zones, within: [:canvas, :motif], receiver: "Ornament", identity: :ordinal
  native_record :layer, within: [:canvas, :motif], receiver: "Ornament"
  native_field :layer, :sector
  native_record :colony, within: :canvas, receiver: "Ornament", identity: :ordinal, positions: [:motif]
  native_field :colony, :region
  native_field :colony, :scale
  native_field :colony, :rotate
  native_record :stamp, within: :canvas, receiver: "Ornament", identity: :ordinal, positions: [:motif]
  native_field :stamp, :at
  native_field :stamp, :scale
  native_field :stamp, :rotate
  native_record :rays, within: [:canvas, :motif, :layer], receiver: "Ornament", identity: :ordinal, positions: [:count]
  native_field :rays, :from, calls: [:radial]
  native_field :rays, :to, calls: [:radial]
  native_field :rays, :width
  native_field :rays, :sector
  native_record :arcs, within: [:canvas, :motif, :layer], receiver: "Ornament", identity: :ordinal, positions: [:count]
  native_field :arcs, :radius, calls: [:radial]
  native_field :arcs, :sector
  native_field :arcs, :sweep
  native_field :arcs, :width
  native_record :center, within: [:canvas, :motif, :layer], receiver: "Ornament", identity: :ordinal
  native_field :center, :radius, calls: [:radial]
  native_record :petals, within: [:canvas, :motif, :layer], receiver: "Ornament", identity: :ordinal, positions: [:count]
  native_field :petals, :radius, calls: [:radial]
  native_field :petals, :length
  native_field :petals, :width
  native_field :petals, :sector
  native_record :confetti, within: [:canvas, :motif, :layer], receiver: "Ornament", identity: :ordinal, positions: [:count]
  native_field :confetti, :radius, calls: [:radial]
  native_field :confetti, :sector
  native_field :confetti, :size
  native_field :confetti, :between
  native_field :confetti, :density
  native_record :capsules, within: [:canvas, :motif, :layer], receiver: "Ornament", identity: :ordinal, positions: [:count]
  native_field :capsules, :radius, calls: [:radial]
  native_field :capsules, :sector
  native_field :capsules, :between
  native_field :capsules, :length
  native_field :capsules, :width
  native_field :capsules, :colors
  native_record :spokes, within: [:canvas, :motif, :layer], receiver: "Ornament", identity: :ordinal, positions: [:count]
  native_field :spokes, :radius, calls: [:radial]
  native_field :spokes, :sector
  native_field :spokes, :between
  native_field :spokes, :length
  native_field :spokes, :width
  native_field :spokes, :tip
end

workbench :abstract_motifs do
  view :design, projection: :design do
    content_inspector
    surface do
      layout :workspace, binding: :navigation, display: "Browse sections" do
        layout :canvas_editor, binding: :columns, display: "Canvas" do
          component :canvas_list, widget: :record_list, binding: :records, command: :select, definition: :canvas, display: "Canvas declarations"
          component :canvas_fields, widget: :record_properties, binding: :record, command: :edit_properties, definition: :canvas, display: "Source fields"
        end
        layout :palette_editor, binding: :columns, display: "Palette" do
          component :palette_list, widget: :record_list, binding: :records, command: :select, definition: :palette, display: "Palette declarations"
          component :palette_fields, widget: :record_properties, binding: :record, command: :edit_properties, definition: :palette, display: "Source fields"
        end
        layout :style_editor, binding: :columns, display: "Style" do
          component :style_list, widget: :record_list, binding: :records, command: :select, definition: :style, display: "Style declarations"
          component :style_fields, widget: :record_properties, binding: :record, command: :edit_properties, definition: :style, display: "Source fields"
        end
        layout :motif_editor, binding: :columns, display: "Motif" do
          component :motif_list, widget: :record_list, binding: :records, command: :select, definition: :motif, display: "Motif declarations"
          component :motif_fields, widget: :record_properties, binding: :record, command: :edit_properties, definition: :motif, display: "Source fields"
        end
        layout :radial_zones_editor, binding: :columns, display: "Radial Zones" do
          component :radial_zones_list, widget: :record_list, binding: :records, command: :select, definition: :radial_zones, display: "Radial zones declarations"
          component :radial_zones_fields, widget: :record_properties, binding: :record, command: :edit_properties, definition: :radial_zones, display: "Source fields"
        end
        layout :layer_editor, binding: :columns, display: "Layer" do
          component :layer_list, widget: :record_list, binding: :records, command: :select, definition: :layer, display: "Layer declarations"
          component :layer_fields, widget: :record_properties, binding: :record, command: :edit_properties, definition: :layer, display: "Source fields"
        end
        layout :colony_editor, binding: :columns, display: "Colony" do
          component :colony_list, widget: :record_list, binding: :records, command: :select, definition: :colony, display: "Colony declarations"
          component :colony_fields, widget: :record_properties, binding: :record, command: :edit_properties, definition: :colony, display: "Source fields"
        end
        layout :stamp_editor, binding: :columns, display: "Stamp" do
          component :stamp_list, widget: :record_list, binding: :records, command: :select, definition: :stamp, display: "Stamp declarations"
          component :stamp_fields, widget: :record_properties, binding: :record, command: :edit_properties, definition: :stamp, display: "Source fields"
        end
        layout :shapes, binding: :tabs, display: "Shapes" do
          layout :rays_editor, binding: :columns, display: "Rays" do
            component :rays_list, widget: :record_list, binding: :records, command: :select, definition: :rays, display: "Rays declarations"
            component :rays_fields, widget: :record_properties, binding: :record, command: :edit_properties, definition: :rays, display: "Source fields"
          end
          layout :arcs_editor, binding: :columns, display: "Arcs" do
            component :arcs_list, widget: :record_list, binding: :records, command: :select, definition: :arcs, display: "Arcs declarations"
            component :arcs_fields, widget: :record_properties, binding: :record, command: :edit_properties, definition: :arcs, display: "Source fields"
          end
          layout :center_editor, binding: :columns, display: "Center" do
            component :center_list, widget: :record_list, binding: :records, command: :select, definition: :center, display: "Center declarations"
            component :center_fields, widget: :record_properties, binding: :record, command: :edit_properties, definition: :center, display: "Source fields"
          end
          layout :petals_editor, binding: :columns, display: "Petals" do
            component :petals_list, widget: :record_list, binding: :records, command: :select, definition: :petals, display: "Petals declarations"
            component :petals_fields, widget: :record_properties, binding: :record, command: :edit_properties, definition: :petals, display: "Source fields"
          end
          layout :confetti_editor, binding: :columns, display: "Confetti" do
            component :confetti_list, widget: :record_list, binding: :records, command: :select, definition: :confetti, display: "Confetti declarations"
            component :confetti_fields, widget: :record_properties, binding: :record, command: :edit_properties, definition: :confetti, display: "Source fields"
          end
          layout :capsules_editor, binding: :columns, display: "Capsules" do
            component :capsules_list, widget: :record_list, binding: :records, command: :select, definition: :capsules, display: "Capsules declarations"
            component :capsules_fields, widget: :record_properties, binding: :record, command: :edit_properties, definition: :capsules, display: "Source fields"
          end
          layout :spokes_editor, binding: :columns, display: "Spokes" do
            component :spokes_list, widget: :record_list, binding: :records, command: :select, definition: :spokes, display: "Spokes declarations"
            component :spokes_fields, widget: :record_properties, binding: :record, command: :edit_properties, definition: :spokes, display: "Source fields"
          end
        end
      end
    end
  end
end
