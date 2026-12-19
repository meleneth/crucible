# Crucible Charts (proposal)

A reusable Ruby visualization DSL, independent of Rails, Crucible game semantics and D3's JavaScript API. Potential consumers include Crucible, Rubellum and Meldritch.

Compile declarative Ruby into a validated, deterministic, versioned JSON specification consumed by a reusable D3 renderer. Do not generate arbitrary executable JavaScript per chart. Native Ruby and Ruby WASM should emit equivalent specifications for the same inputs.

## Example: progression

```ruby
Crucible::Charts.define :progression do
  dataset :simulation_results

  dimensions do
    temporal :elapsed
    quantitative :player_power
    quantitative :enemy_power
    categorical :strategy
  end

  chart :power_curve do
    line do
      x :elapsed
      y :player_power
      color :strategy
    end

    line do
      x :elapsed
      y :enemy_power
      stroke_dash [4, 4]
    end

    interaction :zoom
    interaction :pan
    interaction :crosshair
    tooltip :elapsed, :player_power, :strategy
  end
end
```

## Example: linked views

```ruby
Crucible::Charts.define :skill_balance do
  dataset :combat_results

  chart :efficiency do
    scatter do
      x :resource_cost
      y :damage_per_second
      radius :usage_frequency
      color :skill_archetype
    end
    selection :selected_skills, mode: :brush
  end

  chart :damage_distribution do
    histogram do
      x :damage
      bins 50
    end
    filter_by :selected_skills
  end

  chart :skill_details do
    table :skill, :damage, :resource_cost
    filter_by :selected_skills
  end
end
```

These examples are proposed syntax, not executable APIs. Resolve dimension declarations, selection identity, filtering scope and scale semantics before freezing the contract.

## Implementation direction

- Named datasets, typed dimensions, units, marks, encodings, scales, axes, legends and tooltips.
- Explicit data transforms and linked selections; Carbn may project selection state and invalidation without becoming a chart-core dependency.
- Validation rejects missing fields, incompatible encodings, unsupported marks, invalid parameters and unresolved selections.
- Versioned JSON schema with deterministic output; data-only renderer inputs, no eval or arbitrary JavaScript.
- Start with line, scatter, histogram and table; add graph, heatmap and other marks when real use cases require them.
- Pin D3 dependencies and serve local assets, not a runtime CDN. Test native/WASM specification parity, renderer behavior, linked filtering and accessibility.

The Mobilis scaffold declares the local gem only. Compiler and renderer implementation remain future work.
