# Lab templates

Initial executable templates live in Crucible::Labs. They are authored contracts for experiments, not complete runtime adapters.

## Fairlanes

Source audit: ruby/fairlanes_content/lib/fairlanes_content/models.rb, scripts/fairlanes_content_declarations.rb, src/fl/skills/skill_scaling.cpp and src/fl/ecs/components/timed_buffs.hpp in meleneth/fairlanes. Existing content owns equipment policy, materials, consumables, skills and monsters. The C++ runtime owns combat, scaling, timing and buff expiration.

First template exposes those content categories and an encounter operation signature. It is not a lossless import of the existing DSL. The next adapter should consume FairlanesContent's validated declaration model and its regression harness instead of evaluating a second combat engine. In particular, skill scaling uses integer truncation and clamps at distinct points; the generic modifier demonstration must not be treated as its equivalent.

Planned labs: encounter comparison, equipment budget and allocation, skill learning distributions, timed buffs, biome progression, profession throughput.

## Rovlem

Source audit: meleneth/rovlem src/stores/skill.ts. Existing prototype implements Fishing and Cooking, item input/output, experience, levels and action ticks. Template extends this direction with explicitly modeled prices and upgrades; these are proposed design fields, not an import of existing runtime data.

First calculation: steady-state actions, resource production/consumption, XP and net sale value per hour. Assumes uninterrupted actions at a fixed positive duration, guaranteed outputs and input availability. Does not model finite inventory, random duration, market behavior, offline progress or competing actions.

The separate Rovlem skill-progression starter demonstrates authored skill
records, action XP and duration, and typed level gates:

    requires :smithing, level: 40
    requires :mining, level: 30

The relationship editor and graph preserve these attributes, and the action
rate query reports XP/hour. The graph still treats skills as structural
prerequisites, not numeric player-state predicates; no levelling curve or
time-to-unlock simulation is implied.

Planned labs: production chains, time-to-unlock, upgrade payback, resource bottlenecks, strategy comparisons, astrology-like modifiers, finite inventory and discrete event simulation.

## Modifiers

```ruby
require "crucible"
pipeline = Crucible::Modifiers.pipeline do
  stage :flat, mode: :flat
  stage :increased, mode: :additive
  stage :more, mode: :multiplicative
  stage :cap, mode: :clamp, maximum: 500
  stage :integer, mode: :round, method: :floor
end
result = pipeline.evaluate(100, [
  {id: :equipment, stage: :increased, amount: "0.20"},
  {id: :potion, stage: :increased, amount: "0.20"},
  {id: :special, stage: :more, amount: "0.50"}
])
# 210, with exact rational per-stage trace
```

Stage names define independent stacking groups, evaluated in declaration order. Flat adds absolute amounts, additive multiplies by one plus the sum of fractional rates, multiplicative multiplies by each one-plus-rate. Clamp and rounding are explicit stages. Rates use 0.2 for 20%, not 20. Multiplicative factors below zero are rejected. Additive totals may be negative; choose explicit clamps if inappropriate. Modifier IDs are unique within an evaluation. Conditions, duration, exclusivity and refresh policies are outside this numeric layer and remain future work. Rational values should be encoded explicitly (numerator/denominator) when publishing calculation results to JSON; no wire format is committed yet.

Both templates and calculations are headless. Browser lab surfaces, D3 bindings, game adapters and runtime verification remain outstanding.
