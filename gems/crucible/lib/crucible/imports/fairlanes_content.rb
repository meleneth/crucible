# frozen_string_literal: true

# Authoritative content declarations for generated C++ runtime definitions,
# tests, and review docs. Handwritten C++ implements the execution mechanics
# selected and configured by these declarations.

visual :flame_wave
visual :shock
visual :rocks_fall
visual :poison_cloud
visual :holy_nova
visual :blood_bloom
visual :frost_crack
visual :void_ripple
visual :starfire
visual :observe

# Equipment balance is content policy. EquipmentStat remains a closed C++
# mechanical category; these declarations define how each category is budgeted
# and valued without changing the deterministic allocation algorithms.
equipment_tier_policy :worn, minimum_budget: 1, maximum_budget: 2, minimum_level: 1
equipment_tier_policy :plain, minimum_budget: 2, maximum_budget: 4, minimum_level: 1
equipment_tier_policy :sturdy, minimum_budget: 4, maximum_budget: 6, minimum_level: 10
equipment_tier_policy :fine, minimum_budget: 6, maximum_budget: 9, minimum_level: 25
equipment_tier_policy :excellent, minimum_budget: 9, maximum_budget: 13, minimum_level: 40
equipment_tier_policy :masterwork, minimum_budget: 13, maximum_budget: 18, minimum_level: 55
equipment_tier_policy :mythic, minimum_budget: 18, maximum_budget: 24, minimum_level: 75

equipment_stat_policy :attack, budget_cost: 1, allocation_yield: 1,
                      combat_value_coefficient: 6
equipment_stat_policy :armor, budget_cost: 1, allocation_yield: 1,
                      combat_value_coefficient: 6
equipment_stat_policy :max_hp, budget_cost: 1, allocation_yield: 3,
                      combat_value_coefficient: 2
%i[physical magical fire ice lightning].each do |stat|
  equipment_stat_policy stat, budget_cost: 1, allocation_yield: 5,
                        combat_value_coefficient: 1
end

equipment_default_stat_weights attack: 30, armor: 30, max_hp: 35, physical: 15,
                               magical: 15, fire: 15, ice: 15, lightning: 15
weapon_weights = {attack: 100, armor: 5, max_hp: 20, physical: 5,
                  magical: 5, fire: 5, ice: 5, lightning: 5}
armor_weights = {attack: 10, armor: 100, max_hp: 70, physical: 45,
                 magical: 45, fire: 45, ice: 45, lightning: 45}
cape_weights = {attack: 20, armor: 60, max_hp: 60, physical: 80,
                magical: 80, fire: 80, ice: 80, lightning: 80}
jewelry_weights = {attack: 60, armor: 45, max_hp: 70, physical: 70,
                   magical: 70, fire: 70, ice: 70, lightning: 70}
%i[mainhand offhand knife].each do |slot|
  equipment_slot_stat_weights slot, weights: weapon_weights
end
%i[chest helm pants belt boots gloves sleeves].each do |slot|
  equipment_slot_stat_weights slot, weights: armor_weights
end
equipment_slot_stat_weights :cape, weights: cape_weights
%i[necklace ring_1 ring_2].each do |slot|
  equipment_slot_stat_weights slot, weights: jewelry_weights
end
equipment_autonomy_policy minimum_combat_value_improvement: 5

consumable :healing_potion, display: "Healing Potion", magnitude: 12
consumable :adrenaline_potion, display: "Adrenaline Potion", magnitude: 6
consumable :reflex_potion, display: "Reflex Potion", magnitude: 6
consumable :attack_flask, display: "Attack Flask", magnitude: 3, duration_seconds: 120
consumable :armor_flask, display: "Armor Flask", magnitude: 3, duration_seconds: 120
consumable :tempo_flask, display: "Tempo Flask", magnitude: 20, duration_seconds: 120

material :woodland_herb, display: "Woodland Herb", biome: :origin_woodland_tower,
         profession: :herbalism, tier: 1, duration_seconds: 20, quantity: 2, experience: 6
material :woodland_fiber, display: "Woodland Fiber", biome: :origin_woodland_tower,
         profession: :scavenging, tier: 1, duration_seconds: 20, quantity: 2, experience: 6
material :woodland_thread, display: "Woodland Thread", biome: :origin_woodland_tower,
         profession: :scavenging, tier: 1, duration_seconds: 20, quantity: 2, experience: 6
material :woodland_hide, display: "Woodland Hide", biome: :origin_woodland_tower,
         profession: :scavenging, tier: 1, duration_seconds: 25, quantity: 2, experience: 7,
         combat_drop_quantity: 1
material :plains_bloom, display: "Plains Bloom", biome: :origin_plains_tower,
         profession: :herbalism, tier: 2, duration_seconds: 25, quantity: 2, experience: 8
material :plains_leather, display: "Plains Leather", biome: :origin_plains_tower,
         profession: :scavenging, tier: 2, duration_seconds: 30, quantity: 2, experience: 9,
         combat_drop_quantity: 1
material :swamp_reagent, display: "Swamp Reagent", biome: :origin_murky_swamp_tower,
         profession: :herbalism, tier: 3, duration_seconds: 35, quantity: 2, experience: 11,
         combat_drop_quantity: 1
material :cave_ore, display: "Cave Ore", biome: :origin_caves_tower,
         profession: :mining, tier: 4, duration_seconds: 40, quantity: 2, experience: 13,
         combat_drop_quantity: 1
material :desert_salt, display: "Desert Salt", biome: :origin_desert_tower,
         profession: :mining, tier: 5, duration_seconds: 45, quantity: 2, experience: 15,
         combat_drop_quantity: 1

recipe :healing_potion, display: "Healing Potion", profession: :alchemy,
       required_proficiency: 0, duration_seconds: 30, experience: 8,
       inputs: {woodland_herb: 2}, output: {kind: :consumable, id: :healing_potion, quantity: 1}
recipe :adrenaline_potion, display: "Adrenaline Potion", profession: :alchemy,
       required_proficiency: 2, duration_seconds: 35, experience: 10,
       inputs: {plains_bloom: 2}, output: {kind: :consumable, id: :adrenaline_potion, quantity: 1}
recipe :reflex_potion, display: "Reflex Potion", profession: :alchemy,
       required_proficiency: 2, duration_seconds: 35, experience: 10,
       inputs: {woodland_herb: 1, plains_bloom: 1},
       output: {kind: :consumable, id: :reflex_potion, quantity: 1}
recipe :attack_flask, display: "Attack Flask", profession: :alchemy,
       required_proficiency: 5, duration_seconds: 50, experience: 14,
       inputs: {swamp_reagent: 2, cave_ore: 1},
       output: {kind: :consumable, id: :attack_flask, quantity: 1}
recipe :armor_flask, display: "Armor Flask", profession: :alchemy,
       required_proficiency: 5, duration_seconds: 50, experience: 14,
       inputs: {cave_ore: 2}, output: {kind: :consumable, id: :armor_flask, quantity: 1}
recipe :cloth_chest, display: "Woven Cloth Chest", profession: :tailoring,
       required_proficiency: 0, duration_seconds: 40, experience: 10,
       inputs: {woodland_fiber: 3},
       output: {kind: :equipment, slot: :chest, armor_kind: :cloth, tier: :plain,
                biome: :origin_woodland_tower}
recipe :threaded_gloves, display: "Threaded Cloth Gloves", profession: :tailoring,
       required_proficiency: 0, duration_seconds: 35, experience: 9,
       inputs: {woodland_thread: 2},
       output: {kind: :equipment, slot: :gloves, armor_kind: :cloth, tier: :plain,
                biome: :origin_woodland_tower}
recipe :leather_chest, display: "Worked Leather Chest", profession: :leatherworking,
       required_proficiency: 0, duration_seconds: 40, experience: 10,
       inputs: {woodland_hide: 3},
       output: {kind: :equipment, slot: :chest, armor_kind: :leather, tier: :plain,
                biome: :origin_woodland_tower}
recipe :plate_chest, display: "Forged Plate Chest", profession: :smithing,
       required_proficiency: 0, duration_seconds: 45, experience: 12,
       inputs: {cave_ore: 3},
       output: {kind: :equipment, slot: :chest, armor_kind: :plate, tier: :plain,
                biome: :origin_caves_tower}
recipe :ore_hammer, display: "Cave Ore Hammer", profession: :smithing,
       required_proficiency: 0, duration_seconds: 45, experience: 12,
       inputs: {cave_ore: 3},
       output: {kind: :equipment, slot: :mainhand, armor_kind: :none, tier: :plain,
                biome: :origin_caves_tower}

status :poison,
       display: "Poison",
       component: "Poison",
       palette_index: 20

status :dire_bleed,
       display: "Dire Bleed",
       debug_name: "dire-bleed",
       component: "DireBleed",
       palette_index: 6

status :freeze,
       display: "Frozen",
       component: "Freeze",
       palette_index: 27

skill :observe,
      learn_chance_percent: 0,
      random_combat: false,
      execution: :observe,
      visual: :observe,
      tags: %i[observe utility],
      declarative_shape: :handwritten_behavior

skill :flee,
      learn_chance_percent: 0,
      flee_success_percent: 65,
      execution: :flee,
      tags: %i[utility escape],
      declarative_shape: :handwritten_behavior

skill :thump,
      learn_chance_percent: 20,
      execution: :thump_like,
      tags: %i[physical blunt melee enemy damage],
      declarative_shape: :handwritten_behavior

skill :eviscerate,
      learn_chance_percent: 2,
      execution: :eviscerate,
      tags: %i[physical slashing bleed melee enemy damage],
      declarative_shape: :handwritten_behavior

skill_study :eviscerate, duration_seconds: 120, required_proficiency: 0

skill :poison,
      learn_chance_percent: 5,
      execution: :poison,
      tags: %i[poison enemy debuff poison_status natural],
      declarative_shape: :handwritten_behavior

skill :cold_snap,
      learn_chance_percent: 5,
      execution: :cold_snap,
      tags: %i[cold spell enemy damage slow_status],
      declarative_shape: :handwritten_behavior

skill :flame_strike,
      learn_chance_percent: 5,
      execution: :flame_strike,
      visual: :flame_wave,
      tags: %i[fire spell enemy damage],
      declarative_shape: :handwritten_behavior

skill :flame_wave,
      learn_chance_percent: 2,
      execution: :flame_wave,
      visual: :flame_wave,
      tags: %i[fire area spell group damage],
      declarative_shape: :handwritten_behavior

decal_skill :joltspasm,
            visual: :shock,
            tags: %i[lightning control enemy damage]

decal_skill :rocks_fall,
            visual: :rocks_fall,
            tags: %i[physical earth blunt area group damage]

decal_skill :sour_breath,
            visual: :poison_cloud,
            tags: %i[acid disease area group damage]

decal_skill :mercyburst,
            visual: :holy_nova,
            tags: %i[holy spell ally healing heal]

decal_skill :blood_bloom,
            visual: :blood_bloom,
            tags: %i[bleed healing area group damage]

decal_skill :ice_splitter,
            visual: :frost_crack,
            tags: %i[cold piercing projectile enemy damage]

decal_skill :gravity_sigh,
            visual: :void_ripple,
            tags: %i[gravity control area group damage]

skill :bump,
      learn_chance_percent: 20,
      execution: :thump_like,
      tags: %i[physical blunt melee enemy damage],
      declarative_shape: :handwritten_behavior

skill :squish,
      learn_chance_percent: 20,
      execution: :thump_like,
      tags: %i[physical blunt control melee enemy damage],
      declarative_shape: :handwritten_behavior

skill :smack,
      learn_chance_percent: 20,
      execution: :thump_like,
      tags: %i[physical blunt melee enemy damage],
      declarative_shape: :handwritten_behavior

skill :brace,
      learn_chance_percent: 100,
      execution: :placeholder_effect,
      tags: %i[physical self buff shield_status martial],
      declarative_shape: :generated_runtime_behavior

[
  [:thump_around, :group_damage, %i[physical blunt melee group damage natural]],
  [:rake_line, :group_damage, %i[physical slashing melee group damage bleed_status natural]],
  [:smackdown_sweep, :group_damage, %i[physical blunt melee group damage natural]],
  [:bumper_rush, :group_damage, %i[physical blunt melee group damage natural]],
  [:kindle_wound, :damage_strike, %i[fire spell enemy damage burn_status]],
  [:cinder_veil, :placeholder_effect, %i[fire spell ally buff shield_status]],
  [:frost_fan, :group_damage, %i[cold spell group damage]],
  [:rime_armor, :placeholder_effect, %i[cold spell ally buff shield_status]],
  [:whiteout, :placeholder_effect, %i[cold air group debuff blind_status]],
  [:forked_jolt, :damage_strike, %i[lightning spell random_enemy damage]],
  [:static_field, :group_damage, %i[lightning field group damage slow_status]],
  [:overcharge, :placeholder_effect, %i[lightning self buff]],
  [:mercywave, :group_heal, %i[holy spell all_allies healing heal]],
  [:clearbell, :placeholder_effect, %i[holy spell ally cleanse]],
  [:hush_hex, :placeholder_effect, %i[holy spell enemy debuff silence_status]],
  [:choirguard, :placeholder_effect, %i[holy song all_allies buff shield_status]],
  [:miasma_cloud, :placeholder_effect, %i[poison rot field group poison_status debuff]],
  [:rot_bloom, :group_damage, %i[rot plant group damage debuff]],
  [:root_leech, :damage_strike, %i[plant rot enemy damage drain slow_status]],
  [:pebble_spit, :damage_strike, %i[physical earth blunt projectile ranged enemy damage]],
  [:cave_in, :group_damage, %i[earth trap group damage slow_status]],
  [:weight_of_tuesday, :placeholder_effect, %i[gravity void spell group debuff slow_status]],
  [:snap_shot, :damage_strike, %i[ballistic ranged enemy damage industrial]],
  [:burst_fire, :group_damage, %i[ballistic ranged group damage industrial]],
  [:suppressing_fire, :group_damage, %i[ballistic ranged group damage debuff slow_status industrial]],
  [:smoke_screen, :placeholder_effect, %i[industrial field group debuff blind_status]],
  [:field_dressing, :single_heal, %i[martial ally healing heal]],
  [:laser_stitch, :damage_strike, %i[laser ranged enemy damage cybernetic]],
  [:laser_sweep, :group_damage, %i[laser ranged group damage cybernetic]],
  [:packet_storm, :damage_strike, %i[data ranged random_enemy damage cybernetic]],
  [:signal_jam, :placeholder_effect, %i[data enemy debuff silence_status]],
  [:reboot_pulse, :group_heal, %i[data all_allies cleanse healing heal]],
  [:clock_up, :placeholder_effect, %i[data ally buff haste_status]],
  [:blue_screen, :placeholder_effect, %i[data group debuff stun_status silence_status]],
  [:null_pointer, :damage_strike, %i[void data enemy damage execute]],
  [:event_horizon, :group_damage, %i[gravity void all_enemies damage slow_status]],
  [:bite, :damage_strike, %i[physical piercing melee enemy damage beast]],
  [:pack_howl, :placeholder_effect, %i[song group buff beast natural]],
  [:claw, :damage_strike, %i[physical slashing melee enemy damage beast]],
  [:shell_guard, :placeholder_effect, %i[physical self buff shield_status natural]],
  [:venom_needle, :damage_strike, %i[poison piercing ranged enemy damage poison_status natural]],
  [:web_snare, :placeholder_effect, %i[trap enemy debuff slow_status vermin natural]],
  [:gnat_cloud, :placeholder_effect, %i[poison air group debuff blind_status vermin]],
  [:burrow, :placeholder_effect, %i[earth self buff natural]],
  [:battle_focus, :placeholder_effect, %i[martial self buff]],
  [:grenade_lob, :group_damage, %i[ballistic trap group damage industrial]],
  [:armor_plate, :placeholder_effect, %i[industrial self buff shield_status machine]],
  [:signal_flare, :placeholder_effect, %i[fire holy field group debuff industrial]],
  [:checksum_ward, :placeholder_effect, %i[data ally buff shield_status cybernetic]],
  [:plasma_arc, :damage_strike, %i[plasma lightning ranged enemy damage cybernetic]],
].each do |id, execution, tags|
  skill id,
        learn_chance_percent: 5,
        execution: execution,
        **(id == :kindle_wound ? {visual: :flame_wave} : {}),
        tags: tags,
        declarative_shape: execution == :placeholder_effect ? :placeholder_effect : :generated_runtime_behavior
end

skill :starblaze,
      learn_chance_percent: 1,
      execution: :decal_strike,
      visual: :starfire,
      tags: %i[fire arcane spell enemy damage],
      declarative_shape: :decal_strike

skill :cinderburst,
      learn_chance_percent: 5,
      execution: :status_detonation,
      consumes_status: :burn,
      effect_damage: 8,
      visual: :flame_wave,
      tags: %i[fire spell enemy damage],
      declarative_shape: :generated_runtime_behavior

skill :visitor_fall,
      learn_chance_percent: 1,
      execution: :group_damage,
      effect_damage: 80,
      visual: :starfire,
      tags: %i[physical celestial area all_enemies damage],
      declarative_shape: :generated_runtime_behavior

random_combat_skills(
  :visitor_fall,
  :cinderburst,
  :flee,
  :thump,
  :eviscerate,
  :poison,
  :cold_snap,
  :flame_strike,
  :flame_wave,
  :bump,
  :squish,
  :smack,
  :brace,
  :joltspasm,
  :rocks_fall,
  :sour_breath,
  :mercyburst,
  :blood_bloom,
  :ice_splitter,
  :gravity_sigh,
  :thump_around,
  :rake_line,
  :smackdown_sweep,
  :bumper_rush,
  :kindle_wound,
  :cinder_veil,
  :frost_fan,
  :rime_armor,
  :whiteout,
  :forked_jolt,
  :static_field,
  :overcharge,
  :mercywave,
  :clearbell,
  :hush_hex,
  :choirguard,
  :miasma_cloud,
  :rot_bloom,
  :root_leech,
  :pebble_spit,
  :cave_in,
  :weight_of_tuesday,
  :snap_shot,
  :burst_fire,
  :suppressing_fire,
  :smoke_screen,
  :field_dressing,
  :laser_stitch,
  :laser_sweep,
  :packet_storm,
  :signal_jam,
  :reboot_pulse,
  :clock_up,
  :blue_screen,
  :null_pointer,
  :event_horizon,
  :bite,
  :pack_howl,
  :claw,
  :shell_guard,
  :venom_needle,
  :web_snare,
  :gnat_cloud,
  :burrow,
  :battle_focus,
  :grenade_lob,
  :armor_plate,
  :signal_flare,
  :checksum_ward,
  :plasma_arc,
  :starblaze
)

# Affinity/scaling is explicit content. Coefficients are first-pass balance data;
# the relationship and effect dimension are the runtime contract.
plate_damage = %i[thump eviscerate bump smack rocks_fall thump_around rake_line
                  smackdown_sweep bumper_rush bite claw]
leather_damage = %i[ice_splitter pebble_spit snap_shot burst_fire suppressing_fire
                    laser_stitch laser_sweep packet_storm venom_needle grenade_lob plasma_arc]
cloth_control = %i[poison cold_snap squish joltspasm gravity_sigh web_snare gnat_cloud cave_in
                   weight_of_tuesday smoke_screen hush_hex signal_jam blue_screen whiteout]
plate_mitigation = %i[brace shell_guard armor_plate cinder_veil rime_armor burrow checksum_ward choirguard]
neutral_healing = %i[mercyburst mercywave field_dressing reboot_pulse]
neutral_policy = %i[observe flee clearbell pack_howl battle_focus miasma_cloud overcharge clock_up signal_flare]

plate_damage.each { |id| skill_scaling id, affinity: :plate, stat: :none, dimension: :damage, base: 1, numerator: 0, cap: 0 }
skill_scaling :thump, affinity: :plate, stat: :attack, dimension: :damage, base: 1, numerator: 1, cap: 40
skill_scaling :eviscerate, affinity: :plate, stat: :none, dimension: :damage, base: 10, numerator: 0, cap: 0
leather_damage.each { |id| skill_scaling id, affinity: :leather, stat: :attack, dimension: :damage, base: 1, numerator: 1, denominator: 2, cap: 30 }
control_bases = {poison: 27, cold_snap: 30, squish: 1, joltspasm: 1, gravity_sigh: 1,
                 web_snare: 25, gnat_cloud: 30, cave_in: 1, weight_of_tuesday: 35,
                 smoke_screen: 35, hush_hex: 24, signal_jam: 30, blue_screen: 12,
                 whiteout: 45}
cloth_control.each { |id| skill_scaling id, affinity: :cloth, stat: :armor, dimension: :control, base: control_bases.fetch(id), numerator: 1, denominator: 2, cap: 20 }
mitigation_bases = {brace: 35, shell_guard: 35, armor_plate: 60, cinder_veil: 25,
                    rime_armor: 40, burrow: 45, checksum_ward: 45, choirguard: 30}
plate_mitigation.each { |id| skill_scaling id, affinity: :plate, stat: :armor, dimension: :mitigation, base: mitigation_bases.fetch(id), numerator: 2, cap: 35 }
healing_bases = {mercyburst: 5, mercywave: 4, field_dressing: 5, reboot_pulse: 4}
neutral_healing.each { |id| skill_scaling id, affinity: :neutral, stat: :armor, dimension: :healing, base: healing_bases.fetch(id), numerator: 1, denominator: 3, cap: 20, affinity_percent: 0 }
neutral_bases = {observe: 0, flee: 65, clearbell: 0, pack_howl: 25, battle_focus: 15,
                 miasma_cloud: 25, overcharge: 35, clock_up: 25, signal_flare: 20}
neutral_policy.each { |id| skill_scaling id, affinity: :neutral, stat: :none, dimension: :neutral, base: neutral_bases.fetch(id), affinity_percent: 0 }
skill_scaling :root_leech, affinity: :neutral, stat: :attack, dimension: :damage,
              base: 6, numerator: 1, denominator: 2, cap: 25, affinity_percent: 0

# First character-resource demonstrations. Evaluation reads the pre-cost cast
# snapshot; coefficients are deliberately provisional balance data.
skill_scaling :thump_around, affinity: :plate, stat: :none, dimension: :damage,
              base: 1, resource: :adrenaline, resource_source: :current,
              resource_numerator: 1, resource_denominator: 1, resource_cap: 6
skill_scaling :venom_needle, affinity: :leather, stat: :attack, dimension: :damage,
              base: 4, numerator: 1, denominator: 2, cap: 30,
              resource: :reflexes, resource_source: :current_percent,
              resource_numerator: 1, resource_denominator: 20, resource_cap: 5
skill_resources :thump, resource: :adrenaline, generate_on_hit: 2
skill_resources :thump_around, resource: :adrenaline, cost: 4
skill_resources :brace, resource: :reflexes, restore_on_resolution: 3
skill_resources :web_snare, resource: :reflexes, cost: 4

# Remaining elemental and cross-cycle attacks deliberately have stat scaling but
# no Origin armor preference.
skills.select { |entry| entry.scaling.nil? }.each do |entry|
  dimension = entry.tags.include?(:damage) ? :damage : :neutral
  stat = dimension == :damage ? :attack : :none
  skill_scaling entry.id, affinity: :neutral, stat: stat, dimension: dimension,
                base: dimension == :damage ? [entry.effect_damage, 1].max : 0,
                numerator: dimension == :damage ? 1 : 0, denominator: 2,
                cap: dimension == :damage ? 25 : 0, affinity_percent: 0
end

# Cycle is an explicit content assignment, independent of level and encounter pool.
# Initial themed allocation; review counts in docs/tour/generated/content-balance.md.
monster :field_mouse,
        cycle: :origin,
        hp: 5,
        known_skills: %i[thump],
        pool: :common_woodland

monster :honey_badger,
        cycle: :origin,
        hp: 120,
        known_skills: %i[eviscerate],
        pool: :authored_only

monster :bumpkin_hare,
        cycle: :origin,
        hp: 7,
        level: 2,
        known_skills: %i[bump],
        pool: :common_woodland

monster :scaredy_cat,
        cycle: :origin,
        hp: 6,
        level: 2,
        known_skills: %i[flee thump],
        pool: :common_woodland

monster :mire_squish,
        cycle: :origin,
        hp: 9,
        level: 3,
        known_skills: %i[squish],
        pool: :common_woodland

monster :bark_smack,
        cycle: :origin,
        hp: 12,
        level: 4,
        known_skills: %i[smack],
        pool: :common_woodland

monster :poison_toad,
        cycle: :origin,
        hp: 16,
        level: 5,
        known_skills: %i[poison],
        pool: :common_woodland

monster :yeti,
        cycle: :resonance,
        hp: 40,
        known_skills: %i[cold_snap],
        pool: :common_woodland

monster :salamander,
        cycle: :resonance,
        hp: 24,
        level: 6,
        resistances: {fire: 25},
        known_skills: %i[flame_strike kindle_wound cinderburst],
        pool: :common_woodland

monster :fire_drake,
        cycle: :resonance,
        hp: 500,
        level: 8,
        known_skills: %i[flame_wave],
        pool: :rare_woodland

monster :stormtick_imp,
        cycle: :resonance,
        hp: 10,
        level: 3,
        known_skills: %i[joltspasm],
        pool: :common_woodland

monster :ceiling_grudge,
        cycle: :resonance,
        hp: 18,
        level: 5,
        known_skills: %i[rocks_fall],
        pool: :common_woodland

monster :miasma_toad,
        cycle: :resonance,
        hp: 15,
        level: 4,
        known_skills: %i[sour_breath],
        pool: :common_woodland

monster :choir_wisp,
        cycle: :resonance,
        hp: 12,
        level: 4,
        known_skills: %i[mercyburst],
        pool: :common_woodland

monster :gorecap_sprout,
        cycle: :resonance,
        hp: 16,
        level: 5,
        known_skills: %i[blood_bloom],
        pool: :common_woodland

monster :rimefang_hare,
        cycle: :resonance,
        hp: 13,
        level: 4,
        known_skills: %i[ice_splitter],
        pool: :common_woodland

monster :null_mote,
        cycle: :singularity,
        hp: 14,
        level: 5,
        known_skills: %i[gravity_sigh],
        pool: :common_woodland

[
  [:grass_wolf, "Grass Wolf", 22, 3, %i[bite pack_howl claw], :origin],
  [:bristle_boar, "Bristle Boar", 28, 4, %i[bumper_rush thump shell_guard], :origin],
  [:prairie_meerkat, "Prairie Meerkat", 18, 3, %i[pebble_spit flee thump], :origin],
  [:squirrel_brigand, "Squirrel Brigand", 20, 4, %i[pebble_spit flee thump_around], :origin],
  [:webling_spider, "Webling Spider", 24, 4, %i[venom_needle web_snare bite], :origin],
  [:moss_wolf, "Moss Wolf", 30, 5, %i[claw pack_howl root_leech], :origin],
  [:antler_stag, "Antler Stag", 36, 6, %i[brace bumper_rush smackdown_sweep], :origin],
  [:mosquito_choir, "Mosquito Choir", 24, 5, %i[venom_needle gnat_cloud blood_bloom], :origin],
  [:dragonfly_cutter, "Dragonfly Cutter", 26, 5, %i[rake_line venom_needle flee], :origin],
  [:bog_snail, "Bog Snail", 38, 6, %i[shell_guard squish miasma_cloud], :origin],
  [:cave_bat, "Cave Bat", 20, 3, %i[bite whiteout flee], :origin],
  [:blind_scorpion, "Blind Scorpion", 30, 5, %i[venom_needle burrow bump], :origin],
  [:echo_moth, "Echo Moth", 24, 5, %i[whiteout gnat_cloud flee], :origin],
  [:sand_scorpion, "Sand Scorpion", 32, 5, %i[venom_needle burrow bump], :origin],
  [:tarantula_nomad, "Tarantula Nomad", 34, 6, %i[bite web_snare venom_needle], :origin],
  [:dust_hare, "Dust Hare", 22, 4, %i[bump gnat_cloud flee], :origin],
  [:glass_lizard, "Glass Lizard", 28, 7, %i[laser_stitch venom_needle flee cinder_veil], :resonance],
  [:snail_lantern, "Snail Lantern", 52, 8, %i[mercyburst shell_guard clearbell], :resonance],
  [:briar_hexling, "Briar Hexling", 46, 9, %i[hush_hex root_leech blood_bloom], :resonance],
  [:owlshade, "Owlshade", 44, 9, %i[whiteout hush_hex rake_line], :resonance],
  [:rotcap_elder, "Rotcap Elder", 62, 11, %i[rot_bloom blood_bloom miasma_cloud], :resonance],
  [:carrion_dragonfly, "Carrion Dragonfly", 54, 10, %i[rake_line miasma_cloud blood_bloom], :resonance],
  [:sludge_saint, "Sludge Saint", 68, 12, %i[mercyburst miasma_cloud clearbell], :resonance],
  [:snowdrift_bison, "Snowdrift Bison", 78, 11, %i[bumper_rush rime_armor cold_snap], :resonance],
  [:ice_mote, "Ice Mote", 42, 8, %i[cold_snap whiteout mercyburst], :resonance],
  [:berg_wyrm, "Berg Wyrm", 86, 13, %i[frost_fan ice_splitter cold_snap], :resonance],
  [:prism_newt, "Prism Newt", 50, 10, %i[flame_strike cold_snap joltspasm clearbell], :resonance],
  [:pickaxe_goblin, "Pickaxe Goblin", 92, 14, %i[smackdown_sweep pebble_spit battle_focus], :conflict],
  [:powder_rat, "Powder Rat", 70, 14, %i[grenade_lob flee bite], :conflict],
  [:drill_beetle, "Drill Beetle", 118, 16, %i[armor_plate bumper_rush smack], :conflict],
  [:mine_canary_revenant, "Mine Canary Revenant", 82, 17, %i[whiteout sour_breath clearbell], :conflict],
  [:rust_loader, "Rust Loader", 150, 19, %i[armor_plate smackdown_sweep suppressing_fire], :conflict],
  [:rifle_hare, "Rifle Hare", 86, 14, %i[snap_shot flee battle_focus], :conflict],
  [:trench_wolf, "Trench Wolf", 112, 16, %i[bite pack_howl suppressing_fire], :conflict],
  [:grenadier_badger, "Grenadier Badger", 128, 18, %i[grenade_lob eviscerate battle_focus], :conflict],
  [:shield_bison, "Shield Bison", 170, 20, %i[armor_plate bumper_rush shell_guard], :conflict],
  [:smoke_crow, "Smoke Crow", 96, 17, %i[smoke_screen rake_line signal_flare], :conflict],
  [:swordfish_duelist, "Swordfish Duelist", 120, 18, %i[rake_line battle_focus field_dressing], :conflict],
  [:narwhal_gunner, "Narwhal Gunner", 140, 19, %i[snap_shot burst_fire field_dressing], :conflict],
  [:deck_kraken, "Deck Kraken", 190, 21, %i[smackdown_sweep smoke_screen bumper_rush burst_fire], :conflict],
  [:bilge_eel, "Bilge Eel", 106, 16, %i[joltspasm bite clearbell], :conflict],
  [:chrome_gecko, "Chrome Gecko", 210, 24, %i[laser_stitch flee clock_up], :singularity],
  [:packet_snake, "Packet Snake", 230, 25, %i[venom_needle signal_jam packet_storm], :singularity],
  [:holo_tarantula, "Holo-Tarantula", 250, 26, %i[web_snare laser_sweep packet_storm], :singularity],
  [:neon_orchid, "Neon Orchid", 260, 27, %i[blood_bloom checksum_ward plasma_arc], :singularity],
  [:cache_bat, "Cache Bat", 220, 24, %i[whiteout signal_jam packet_storm], :singularity],
  [:kernel_grudge, "Kernel Grudge", 320, 29, %i[rocks_fall null_pointer event_horizon], :singularity],
  [:fork_bomb_imp, "Fork Bomb Imp", 240, 28, %i[packet_storm overcharge blue_screen], :singularity],
  [:segfault_loader, "Segfault Loader", 360, 30, %i[smackdown_sweep blue_screen reboot_pulse], :singularity],
  [:glass_scorpion, "Glass Scorpion", 275, 26, %i[laser_stitch venom_needle cinder_veil], :singularity],
  [:orbital_yeti, "Orbital Yeti", 390, 31, %i[ice_splitter laser_sweep checksum_ward], :singularity],
  [:null_kraken, "Null Kraken", 430, 32, %i[event_horizon smoke_screen packet_storm smackdown_sweep], :singularity],
  [:blue_screen_wisp, "Blue Screen Wisp", 260, 28, %i[mercywave blue_screen reboot_pulse], :singularity],
  [:starfire_anomaly, "Starfire Anomaly", 320, 24, %i[starblaze flame_wave gravity_sigh], :singularity],
].each do |id, display, hp, level, known_skills, cycle|
  monster id,
          cycle: cycle,
          display: display,
          hp: hp,
          level: level,
          known_skills: known_skills,
          pool: :common_woodland
end



monster :visitor_herald,
        display: "Visitor's Herald",
        cycle: :origin,
        hp: 10000,
        level: 40,
        known_skills: %i[visitor_fall],
        pool: :raid,
        description: "The first shadow cast by the Visitor walks before the falling sky. It has come for every banner in the account."

# Origin monsters retain these sets independently of equipment. Mixed sets gain
# the one matching bonus for each skill; set size never multiplies a single use.
{
  field_mouse: %i[plate], honey_badger: %i[cloth plate], bumpkin_hare: %i[plate],
  scaredy_cat: %i[leather plate], mire_squish: %i[cloth plate], bark_smack: %i[plate],
  poison_toad: %i[cloth], grass_wolf: %i[plate], bristle_boar: %i[plate],
  prairie_meerkat: %i[leather plate], squirrel_brigand: %i[leather plate],
  webling_spider: %i[cloth leather plate], moss_wolf: %i[cloth plate],
  antler_stag: %i[cloth plate], mosquito_choir: %i[cloth leather],
  dragonfly_cutter: %i[leather plate], bog_snail: %i[cloth plate],
  cave_bat: %i[cloth plate], blind_scorpion: %i[cloth leather plate],
  echo_moth: %i[cloth leather], sand_scorpion: %i[cloth leather plate],
  tarantula_nomad: %i[cloth leather plate], dust_hare: %i[cloth plate],
  visitor_herald: %i[cloth leather plate]
}.each { |id, affinities| monster_affinities id, *affinities }

# Bestiary flavor is revealed on encounter; skill discovery remains separate.
{
  field_mouse: "A field mouse with dusty paws and absolute faith in the power of a good thump. Most adventuring careers begin with an argument over its grain.",
  honey_badger: "A low, striped disagreement with teeth. It has never read the food chain and would resent the suggested placement.",
  bumpkin_hare: "Raised between cabbage rows, this hare settles trespassing disputes forehead first. Its ears arrive at the scene slightly later.",
  scaredy_cat: "Every rustle is an ambush and every shadow has teeth. It would very much like to win this fight from somewhere else.",
  mire_squish: "A wandering lump of marsh that has developed opinions about boots. Lost buttons and small bones bob beneath its surface.",
  bark_smack: "A fallen branch too offended to stay fallen. It patrols the woodland looking for someone to blame for the axe marks.",
  poison_toad: "Bright spots advertise a deeply unpleasant dining experience. It regards the entire pond as its personal soaking bowl.",
  yeti: "A shaggy mountain recluse trailing frost into places frost has no business being. The enormous footprints usually lead to stolen lunch.",
  salamander: "A coal-red lizard that sleeps in warm ashes and leaves little scorches on everything it loves. Unfortunately, it is very affectionate.",
  fire_drake: "A furnace with wings and a collector's eye for dry timber. Villages measure its visits in replacement roofs.",
  stormtick_imp: "A twitching little nuisance with thunder caught between its horns. It rubs its feet on the clouds before touching doorknobs.",
  ceiling_grudge: "Something old and bitter clinging to the underside of the world. Even outdoors, it seems convinced there ought to be a ceiling above you.",
  miasma_toad: "A swamp toad swollen with the smells nobody else wanted. Reeds wilt politely when it opens its mouth.",
  choir_wisp: "A wandering note from a song whose singers are long gone. It keeps trying to gather a choir, with little concern for who can carry a tune.",
  gorecap_sprout: "A small red mushroom walking on pale, tangled roots. It grows best where heroic speeches end abruptly.",
  rimefang_hare: "Its winter coat never thaws, and its front teeth shine like broken icicles. Gardeners find frozen bite marks in the cabbages.",
  null_mote: "A speck of absence that makes nearby stones lean toward it. Looking straight at it gives the uneasy impression that something has been erased.",
  grass_wolf: "Its green-gold coat disappears among the seed heads. A ripple moving against the wind may be the only warning the meadow gives you.",
  bristle_boar: "A barrel of bad temper wrapped in thorny bristles. It spends its mornings uprooting things and its afternoons defending the holes.",
  prairie_meerkat: "A self-appointed lookout with a cheek full of pebbles. It reports suspicious activity by throwing the report at it.",
  squirrel_brigand: "A masked woodland robber with elaborate plans for your trail mix. Its hidden caches contain nuts, loose coins, and several other squirrels' maps.",
  webling_spider: "An ambitious young spider convinced every path needs a curtain. Its webs are decorated with the remains of less careful travelers.",
  moss_wolf: "Moss blankets its shoulders and tiny roots lace its fur. When the pack lies still, the forest floor seems unusually well fed.",
  antler_stag: "An old stag carrying a whole winter's worth of branches on its head. It grants right of way to neither travelers nor trees.",
  mosquito_choir: "A cloud of tiny singers rehearsing directly beside your ear. Every performance ends with an unsolicited blood donation.",
  dragonfly_cutter: "Its wings skim the reeds with the sound of scissors closing. Pond keepers admire its elegance from behind thick gloves.",
  bog_snail: "A patient mound of shell and swamp muck. Things left in its path become part of its slow, unpleasant journey.",
  cave_bat: "A leathery bundle of elbows with a very loud sense of direction. It considers every visitor an unreasonable interruption to its hanging time.",
  blind_scorpion: "Sight would only distract it from the footsteps trembling through the stone. Stand still and it may mistake you for tomorrow's problem.",
  echo_moth: "Its dusty wings repeat sounds made long after their owners have left. Following a familiar voice underground is rarely a good idea.",
  sand_scorpion: "A pale scorpion that buries itself beneath a flawless patch of sand. The desert has many such patches and poor labeling.",
  tarantula_nomad: "A long-legged wanderer carrying its home as a bundle of silk. It pitches camp wherever dinner looks likely to stop.",
  dust_hare: "A hare-shaped interruption in a cloud of grit. Nobody has established whether it sheds dust or simply collects every road it crosses.",
  glass_lizard: "Sunlight passes through its scales in thin, dangerous colors. Collectors prize its shed skin; sensible collectors wait until it has gone.",
  snail_lantern: "A warm light glows within its spiral shell. Lost travelers follow it to shelter, provided they have several days to spare.",
  briar_hexling: "A knot of thorns wearing a stolen scrap of cloth like a scholar's robe. It whispers spiteful little verses into passing sleeves.",
  owlshade: "An owl's silhouette with no dependable owl inside it. Its eyes remain visible a moment after the rest has left.",
  rotcap_elder: "A towering mushroom remembering every fallen tree that fed it. Smaller fungi gather at its feet to hear the dampest parts again.",
  carrion_dragonfly: "A heavy dragonfly with stained wings and a taste for battlefields. It circles patiently while the future becomes lunch.",
  sludge_saint: "A figure of dripping mire crowned with a ring of pondweed. The swamp's sick and unwanted gather around its outstretched hands.",
  snowdrift_bison: "A white-backed giant easily mistaken for a harmless hill. The distinction becomes clear when the hill takes offense.",
  ice_mote: "A bright crystal drifting on air too still to carry it. Around it, breath hangs a little longer than it should.",
  berg_wyrm: "A pale serpent tunneling through ancient ice. Sailors call the long grooves on icebergs scratches and try not to imagine the claws.",
  prism_newt: "A jewel-bright amphibian whose colors never agree on the weather. Its favorite rock is simultaneously warm, frosted, and faintly buzzing.",
  pickaxe_goblin: "A tunnel worker with a battered helmet and strong views on mineral rights. It includes your belt buckle in the local deposits.",
  powder_rat: "A soot-furred scavenger nesting in abandoned ammunition crates. Its whiskers smell of burnt matches, which is all the warning you get.",
  drill_beetle: "A burrowing beetle with a corkscrew horn and rivet-like spots. Miners hear it working and briefly assume someone else is on shift.",
  mine_canary_revenant: "A small yellow ghost still trying to warn a mine that no longer listens. Its empty cage swings even when the air is still.",
  rust_loader: "An abandoned loading machine stubbornly finishing an obsolete work order. Everything nearby is classified as material awaiting relocation.",
  rifle_hare: "A sharp-eyed hare shouldering a rifle longer than its burrow. It chews the stock while waiting for a clear shot.",
  trench_wolf: "A scarred pack hunter that learned to follow supply lines. Old wire hangs from its coat, rattling softly between the gunshots.",
  grenadier_badger: "Someone gave a badger a satchel of explosives and then wisely left the area. It has taken to the arrangement with worrying enthusiasm.",
  shield_bison: "A lumbering bison clad in overlapping plates of battlefield salvage. Its herd travels behind it, enjoying the shade and relative safety.",
  smoke_crow: "A black bird nesting in cold chimneys and spent shell casings. Its feathers leave soot on the sky.",
  swordfish_duelist: "An exquisitely offended swordfish with a taste for formal challenges. Nobody knows how it got onto dry land, and asking is apparently an insult.",
  narwhal_gunner: "A tusked marine marksman with salt-crusted sights and impeccable posture. It treats every stretch of shore as a firing range.",
  deck_kraken: "A kraken that outgrew the hold but kept the ship. Several of its arms are still employed as the crew.",
  bilge_eel: "A slick eel thriving in the warm, filthy water beneath the decks. Loose wiring has made it an especially poor thing to step on.",
  chrome_gecko: "A mirror-bright gecko that scampers across machinery without leaving fingerprints. Its reflection sometimes starts running before it does.",
  packet_snake: "A segmented serpent slipping through cables and cracks in communication. Messages emerge from its territory with bite marks in the middle.",
  holo_tarantula: "Eight legs, several conflicting shadows, and no reliable outline. By the time you decide which spider is real, the web has already tightened.",
  neon_orchid: "An electric blossom rooted in discarded circuitry. Its petals glow invitingly above a tangle of cables that used to belong to other things.",
  cache_bat: "A little digital scavenger hoarding echoes of places that no longer exist. Its roost is crowded with yesterday's noises.",
  kernel_grudge: "An ancient fault that has developed a personal objection to continued operation. The ceiling remembers it, even in rooms built yesterday.",
  fork_bomb_imp: "A grinning imp that answers every demand to leave by becoming a committee. None of its members accepts responsibility.",
  segfault_loader: "A cargo machine reaching confidently into spaces that are not there. It pauses after each disaster as though awaiting praise.",
  glass_scorpion: "A transparent scorpion with a bright filament curled inside its tail. Its tracks look delicate; the cuts beside them do not.",
  orbital_yeti: "A shaggy shape drifting past a porthole that should show only stars. Frost gathers on the outside of its helmet; nobody recalls issuing it one.",
  null_kraken: "A vast tangle of arms reaching out of a patch of missing sky. Charts mark its territory with an empty space that keeps getting larger.",
  blue_screen_wisp: "A blue glow carrying the last unfinished thought of a broken machine. It offers reassurance in a voice that has stopped responding.",
  starfire_anomaly: "A wandering knot of stellar heat with no agreed place in the heavens. Shadows point toward it, then reconsider."
}.each do |id, description|
  monsters.find { |entry| entry.id == id }.description = description
end

# Libram descriptions are implementation contracts: include actual numbers,
# damage channels, targets, rank scaling, and status termination conditions.
# Audit against skill_sequence.cpp, thump.cpp, and the ECS status systems.
# Names/tags do not imply effects. Shared prose reflects shared runtime behavior.
skills.each do |entry|
  entry.description = case entry.execution
                      when :thump_like then "Deal 1-5 base physical damage to 1 enemy with a blunt attack. The target's flat Armor reduces the direct hit before the minimum 1 damage floor. Does not use Attack."
                      when :damage_strike, :decal_strike then "Deal 1-5 physical damage to 1 enemy. No additional status or healing effect."
                      when :group_damage then "Deal 1-5 physical damage to each living enemy. No additional status or healing effect."
                      when :single_heal then "Restore 5 HP to one living ally, up to their maximum HP."
                      when :group_heal then "Restore 4 HP to every living ally, up to their maximum HP."
                      end
end

{
  visitor_fall: "Deal 80 physical damage to every living enemy before mitigation, independent of rank. Targets are staggered by 3 beats: the first hit is at beat 12, then 15, 18, and so on. No status effect. The turn finishes 1 beat after the last scheduled hit. Only targets still eligible when the hit lands take damage.",
  rocks_fall: "Deal 1-5 physical damage. Hits only 1 enemy despite its area tags.",
  sour_breath: "Deal 1-5 physical damage. Hits only 1 enemy; applies no Poison or disease.",
  blood_bloom: "Deal 1-5 physical damage. Hits only 1 enemy; causes no bleeding and heals nobody.",
  gravity_sigh: "Deal 1-5 physical damage. Hits only 1 enemy; applies no control effect.",
  reboot_pulse: "Restore 4 HP to each living ally, capped at maximum HP. Does not cleanse statuses.",
  cinderburst: "Detonate an existing burn on one enemy for 8 fire damage, consuming the burn. Requires the burn to still be present when the blast lands.",
  observe: "Spend 12 beats observing, dealing 0 damage. Equipping Observe enables learning from other combatants; its rank caps learnable skill ranks. Observe itself is learned in order, at most 1 rank above the equipped rank, without a chance roll. Combat learning is kept on victory or raid summoning. Learning acquired during a raid is kept on shared victory, even for wiped parties, and lost on shared defeat. Other combat learning is lost on a party wipe.",
  brace: "Arm a combat-local Brace on the user and restore 3 Reflexes, capped by capacity. The next landed direct physical hit is reduced by 35% plus 2 percentage points per effective Armor, capped at 70%, then Brace is spent. Misses, periodic damage, and nonphysical hits do not spend it.",
  flee: "Attempt to leave combat. The escape attempt has a 65% success chance outside raids and 0% in raids.",
  thump: "Deal 1-5 base physical damage to 1 enemy with a blunt attack at rank 1, plus 3 damage per additional rank and the attacker's flat Attack once. A landed damaging hit generates 2 Adrenaline, capped by capacity. Physical resistance applies before percentage status modifiers; the target's flat Armor then reduces the physical portion before the minimum 1 damage floor. Hit at beat 26 + 2 x (rank - 1); finish at beat 31 + 3 x (rank - 1). Higher ranks hit harder but take longer.",
  eviscerate: "Inflict Dire Bleed on 1 enemy: they bleed to death unless it is stopped. Every 3 seconds, starting 3 seconds after application, deal physical damage equal to 10% of their maximum HP at application (rounded down, minimum 1); matching Plate affinity increases each tick by 20% with integer rounding. Periodic damage bypasses flat Attack and Armor. No timeout and no initial hit. Cleanse, target death or leaving combat clears it; source death or removal stops it at the next tick. Reapplication replaces the bleed and restarts its timer.",
  poison: "Poison 1 enemy for 1 magical damage every 3 seconds, starting 3 seconds after application. Base duration is 27 seconds (9 ticks), increased by half effective Armor up to 20 seconds; matching Cloth affinity then increases duration by 20% with integer rounding. No initial hit. Cleanse, target death or leaving combat clears it; source death or removal stops further ticks. Reapplication replaces the poison and restarts its timer.",
  cold_snap: "Freeze 1 enemy, stopping combat readiness. Base duration is 30 seconds, increased by half effective Armor up to 20 seconds; matching Cloth affinity then increases duration by 20% with integer rounding. No initial damage. Casting again while they are frozen clears Freeze and shatters them for ice damage equal to 50% of their maximum HP (rounded down, minimum 1). Freeze can be cleansed and ends on death or leaving combat.",
  flame_strike: "Deal 1-5 physical damage to 1 enemy. The flame animation currently adds no fire damage or Burn.",
  flame_wave: "Deal 1-5 physical damage to each living enemy in sequence, 3 beats apart. The flame animation currently adds no fire damage or Burn.",
  mercyburst: "Restore 5 HP to 1 living ally, capped at their maximum HP.",
  kindle_wound: "Deal 1-5 physical damage to 1 enemy, then apply Burn. Burn deals 3 fire damage every 3 seconds for 3 ticks (9 total) if the target is wounded after the hit or already burning; otherwise 2 per tick (6 total). Replaces an existing Burn. Cleanse, target death or leaving combat clears it; source death stops further ticks.",
  cinder_veil: "Give one ally a shield reducing incoming damage by 25% for 30 seconds.",
  rime_armor: "Give one ally a shield reducing incoming damage by 40% for 36 seconds.",
  whiteout: "Give the enemy team a 45% miss chance on damage, including damage ticks, for 30 seconds. Uses the larger of this chance and Blind; they do not add together.",
  overcharge: "Make the enemy team 35% more vulnerable to damage for 18 seconds.",
  clearbell: "Cleanse 1 ally of all removable negative statuses, including Poison, Freeze and Dire Bleed. Does not remove team-wide field effects or heal HP.",
  hush_hex: "Silence 1 enemy for 24 seconds, preventing use of skills tagged Spell. Other skills remain usable.",
  choirguard: "Give every living ally a shield reducing incoming damage by 30% for 30 seconds.",
  miasma_cloud: "Reduce the enemy team's damage by 25% for 30 seconds.",
  root_leech: "Deal 6 physical damage to 1 enemy and heal the user for 50% of damage dealt (including overkill; rounded down), capped at maximum HP. No Slow is applied.",
  weight_of_tuesday: "Reduce each living enemy's readiness charge rate by 35 percentage points for 30 seconds. Also reduce the enemy team's damage by 20% for 30 seconds.",
  smoke_screen: "Give the enemy team a 35% miss chance on damage, including damage ticks, for 30 seconds. Uses the larger of this chance and Blind; they do not add together.",
  signal_jam: "Reduce the enemy team's damage by 30% for 30 seconds.",
  clock_up: "Increase 1 ally's readiness charge rate by 25 percentage points for 30 seconds. Replaces existing Haste.",
  blue_screen: "Make every living enemy skip 1 turn. Each stun expires when consumed or after 12 seconds, whichever comes first. Does not apply Silence.",
  pack_howl: "Make the enemy team 25% more vulnerable to damage for 24 seconds.",
  shell_guard: "Reduce incoming damage to the user by 35% for 30 seconds.",
  web_snare: "Spend 4 Reflexes when the action begins, then reduce 1 enemy's readiness charge rate by 25 percentage points for 30 seconds. Replaces existing Slow. It is unavailable below 4 Reflexes.",
  thump_around: "Spend 4 Adrenaline when the action begins. Deal 1-5 physical damage to every living enemy, plus up to 6 damage from the pre-cost current Adrenaline snapshot; matching Plate affinity adds 20% after that bonus.",
  venom_needle: "Deal 4 poison damage to 1 enemy, plus half effective Attack (maximum 30) and up to 5 damage from the current percentage of Reflex capacity. Matching Leather affinity adds 20% after those bonuses.",
  gnat_cloud: "Give the enemy team a 30% miss chance on damage, including damage ticks, for 24 seconds. Uses the larger of this chance and Blind; they do not add together.",
  burrow: "Reduce incoming damage to the user by 45% for 30 seconds.",
  battle_focus: "Make the enemy team 15% more vulnerable to damage for 24 seconds.",
  armor_plate: "Reduce incoming damage to the user by 60% for 45 seconds.",
  signal_flare: "Give the enemy team a 20% miss chance on damage, including damage ticks, for 24 seconds. Uses the larger of this chance and Blind; they do not add together.",
  checksum_ward: "Cleanse 1 ally of all removable negative statuses, including Poison, Freeze and Dire Bleed, then reduce incoming damage by 45% for 36 seconds. Does not prevent new statuses or remove team-wide field effects."
}.each do |id, description|
  skills.find { |entry| entry.id == id }.description = description
end

skills.each do |entry|
  raise "Missing libram description: #{entry.id}" if entry.description.to_s.strip.empty?
  raise "Missing libram numbers: #{entry.id}" unless entry.description.match?(/[0-9]/)
end

# Rules are tried in order. Every condition applies to the selected candidate;
# actor conditions can additionally gate a move on the user's health/status.
monster_rules :glass_lizard,
  {skill: :cinder_veil, target: :ally,
   conditions: [{predicate: :missing_status, status: :shield}]},
  {skill: :flee, target: :self, chance_percent: 30,
   conditions: [{subject: :actor, predicate: :hp_below, percent: 30}]},
  {skill: :venom_needle, chance_percent: 35},
  {skill: :laser_stitch}

monster_rules :chrome_gecko,
  {skill: :clock_up, target: :ally,
   conditions: [{predicate: :missing_status, status: :haste}]},
  {skill: :flee, target: :self, chance_percent: 25,
   conditions: [{subject: :actor, predicate: :hp_below, percent: 25}]},
  {skill: :laser_stitch}

monster_rules :drill_beetle,
  {skill: :armor_plate, target: :self,
   conditions: [{predicate: :missing_status, status: :shield}]},
  {skill: :bumper_rush, chance_percent: 40},
  {skill: :smack}

monster_rules :antler_stag,
  {skill: :brace, target: :self, once_per_encounter: true},
  {skill: :bumper_rush},
  {skill: :smackdown_sweep}

monster_rules :bristle_boar,
  {skill: :shell_guard, target: :self, once_per_encounter: true},
  {skill: :bumper_rush},
  {skill: :thump}

monster_rules :prairie_meerkat,
  {skill: :pebble_spit}


monster_rules :salamander,
  {skill: :cinderburst, conditions: [{predicate: :has_status, status: :burn}]},
  {skill: :kindle_wound, conditions: [{predicate: :missing_status, status: :burn}]},
  {skill: :flame_strike}

# Existing special drops. Resistance modifiers apply while equipped.
gear :boots_of_damp_authority, display: "Boots of Damp Authority",
     slot: :boots, armor_kind: :leather, tier: :excellent, weight: 20,
     modifiers: {resistances: {lightning: 20}}
gear :mouse_nibbled_cape, display: "Mouse-Nibbled Cape",
     slot: :cape, armor_kind: :cloth, tier: :fine, weight: 10,
     modifiers: {armor: 1}
gear :woodland_stick, display: "Woodland Stick",
     slot: :mainhand, armor_kind: :none, tier: :plain, weight: 20,
     modifiers: {attack: 2}
gear :stitched_hide, display: "Stitched Hide",
     slot: :chest, armor_kind: :leather, tier: :plain, weight: 20,
     modifiers: {armor: 2}
gear :village_guard_hide, display: "Village Guard Hide",
     slot: :chest, armor_kind: :leather, tier: :plain, weight: 0,
     modifiers: {armor: 1}
gear :hearty_locket, display: "Hearty Locket",
     slot: :necklace, armor_kind: :none, tier: :plain, weight: 20,
     modifiers: {max_hp: 5}
gear :mossbound_cape, display: "Mossbound Cape",
     slot: :cape, armor_kind: :cloth, tier: :plain, weight: 0,
     modifiers: {armor: 3, max_hp: 5}

encounter_pool :woodland_starter, lineups: [
  %i[field_mouse field_mouse field_mouse field_mouse field_mouse],
  %i[field_mouse field_mouse field_mouse bumpkin_hare field_mouse]
]
encounter_pool :woodland_light_physical, lineups: [
  %i[field_mouse bumpkin_hare bumpkin_hare mire_squish field_mouse],
  %i[bumpkin_hare field_mouse mire_squish bumpkin_hare field_mouse]
]
encounter_pool :woodland_heavy_physical, lineups: [
  %i[bark_smack bark_smack bumpkin_hare field_mouse mire_squish],
  %i[bark_smack mire_squish bark_smack bumpkin_hare field_mouse]
]

encounter_pool :woodland_opening, lineups: [
  %i[field_mouse field_mouse bumpkin_hare scaredy_cat mire_squish],
  %i[field_mouse bumpkin_hare bumpkin_hare mire_squish bark_smack]
]
encounter_pool :woodland_deep, lineups: [
  %i[mire_squish bark_smack poison_toad bumpkin_hare field_mouse],
  %i[bark_smack poison_toad mire_squish scaredy_cat field_mouse]
]

tower_pattern :woodland_progression,
              monsters: %i[field_mouse bumpkin_hare mire_squish bark_smack poison_toad]
biome :origin_woodland_tower, display: "Origin Woodland Tower", floors: 100,
      pattern: :woodland_progression,
      overrides: [
        {floor: 1, lineup: %i[field_mouse]},
        {floor: 2, lineup: %i[field_mouse]},
        {floor: 3, lineup: %i[field_mouse field_mouse]},
        {floor: 4, lineup: %i[bumpkin_hare]},
        {floor: 5, lineup: %i[field_mouse bumpkin_hare]},
        {floor: 6, lineup: %i[bark_smack]},
        {floor: 7, lineup: %i[antler_stag], hp_percent: 25},
        {floor: 8, lineup: %i[bark_smack bark_smack]},
        {floor: 9, lineup: %i[field_mouse bumpkin_hare bark_smack]},
        {floor: 10, lineup: %i[antler_stag bark_smack bumpkin_hare]},
        {floor: 50, lineup: %i[honey_badger]}
      ]

# Plains follows Woodland in the first playable Origin route. The historical
# biome brainstorm names wolves and meerkats as its early inhabitants.
encounter_pool :plains_opening, lineups: [
  %i[prairie_meerkat prairie_meerkat grass_wolf field_mouse field_mouse],
  %i[grass_wolf prairie_meerkat prairie_meerkat bumpkin_hare field_mouse]
]
encounter_pool :plains_deep, lineups: [
  %i[grass_wolf bristle_boar prairie_meerkat grass_wolf bristle_boar]
]
tower_pattern :plains_progression,
              monsters: %i[field_mouse prairie_meerkat grass_wolf bristle_boar squirrel_brigand]
biome :origin_plains_tower, display: "Origin Plains Tower", floors: 100,
      pattern: :plains_progression,
      overrides: [
        {floor: 1, lineup: %i[prairie_meerkat]},
        {floor: 2, lineup: %i[prairie_meerkat grass_wolf]},
        {floor: 3, lineup: %i[prairie_meerkat bristle_boar],
         hp_percent: 15,
         cover: {protected: 0, protector: 1, release_skill: :bumper_rush}}
      ]

# Temporary full-tower patterns keep every Origin biome playable while their
# encounter identities and balance are refined through deliberate design work.
tower_pattern :murky_swamp_progression,
              monsters: %i[mosquito_choir dragonfly_cutter bog_snail]
biome :origin_murky_swamp_tower, display: "Origin Murky Swamp Tower", floors: 100,
      pattern: :murky_swamp_progression

tower_pattern :caves_progression,
              monsters: %i[cave_bat blind_scorpion echo_moth]
biome :origin_caves_tower, display: "Origin Caves Tower", floors: 100,
      pattern: :caves_progression

tower_pattern :desert_progression,
              monsters: %i[sand_scorpion tarantula_nomad]
biome :origin_desert_tower, display: "Origin Desert Tower", floors: 100,
      pattern: :desert_progression

# Provisional Origin equipment balance profiles. Canonical design requires
# biome influence, but these particular associations and values remain
# experimental (see brainstorms/equipment-balance.md).
equipment_profile :origin_woodland_tower,
  weights: {attack: 30, armor: 30, max_hp: 40, physical: 20,
            magical: 10, fire: 10, ice: 10, lightning: 10},
  kinds: {armor: 80, weapon: 10, jewelry: 5},
  armor_kinds: {cloth: 50, leather: 50, plate: 0}
equipment_profile :origin_plains_tower,
  weights: {attack: 45, armor: 25, max_hp: 25, physical: 20,
            magical: 10, fire: 15, ice: 10, lightning: 20},
  kinds: {armor: 80, weapon: 10, jewelry: 5},
  armor_kinds: {cloth: 0, leather: 50, plate: 50}
equipment_profile :origin_murky_swamp_tower,
  weights: {attack: 20, armor: 25, max_hp: 45, physical: 15,
            magical: 35, fire: 10, ice: 15, lightning: 15},
  kinds: {armor: 80, weapon: 10, jewelry: 5},
  armor_kinds: {cloth: 50, leather: 0, plate: 50}
equipment_profile :origin_caves_tower,
  weights: {attack: 20, armor: 45, max_hp: 30, physical: 40,
            magical: 15, fire: 10, ice: 25, lightning: 10},
  kinds: {armor: 10, weapon: 10, jewelry: 75},
  armor_kinds: {cloth: 34, leather: 33, plate: 33}
equipment_profile :origin_desert_tower,
  weights: {attack: 40, armor: 20, max_hp: 25, physical: 15,
            magical: 10, fire: 50, ice: 10, lightning: 10},
  kinds: {armor: 10, weapon: 75, jewelry: 10},
  armor_kinds: {cloth: 34, leather: 33, plate: 33}

# Five tower biomes per Cycle. This plan also generates the brainstorming map
# from the live monster declarations and their skill lists.
biome_plan :origin_woodland_tower, cycle: :origin, order: 1,
  monsters: %i[field_mouse honey_badger bumpkin_hare scaredy_cat mire_squish bark_smack poison_toad squirrel_brigand webling_spider moss_wolf antler_stag]
biome_plan :origin_plains_tower, cycle: :origin, order: 2,
  monsters: %i[grass_wolf bristle_boar prairie_meerkat dust_hare]
biome_plan :origin_murky_swamp_tower, cycle: :origin, order: 3,
  monsters: %i[mosquito_choir dragonfly_cutter bog_snail]
biome_plan :origin_caves_tower, cycle: :origin, order: 4,
  monsters: %i[cave_bat blind_scorpion echo_moth]
biome_plan :origin_desert_tower, cycle: :origin, order: 5,
  monsters: %i[sand_scorpion tarantula_nomad]

# Origin recruitment milestones are account-wide committed progression facts.
# Floors 5/25/50/75 feed parties 1/2/3/4 respectively; completing party 4
# exposes all five party-5 roster opportunities in one transition.
origin_recruitment_biomes = %i[
  origin_woodland_tower origin_plains_tower origin_murky_swamp_tower
  origin_caves_tower origin_desert_tower
]
{5 => 1, 25 => 2, 50 => 3, 75 => 4}.each do |floor, destination_party|
  origin_recruitment_biomes.each do |biome|
    recruitment_opportunity :"#{biome.to_s.delete_suffix('_tower')}_floor_#{floor}_recruit",
                            cycle: :origin, biome: biome, floor: floor,
                            destination_party: destination_party
  end
end
5.times do |index|
  recruitment_opportunity :"origin_party_five_recruit_#{index + 1}", cycle: :origin,
                          destination_party: 5, unlocked_by_party_completion: 4
end

biome_plan :resonance_dark_forest_tower, cycle: :resonance, order: 1,
  monsters: %i[briar_hexling owlshade snail_lantern choir_wisp]
biome_plan :resonance_fetid_swamp_tower, cycle: :resonance, order: 2,
  monsters: %i[miasma_toad gorecap_sprout rotcap_elder carrion_dragonfly sludge_saint]
biome_plan :resonance_tundra_tower, cycle: :resonance, order: 3,
  monsters: %i[yeti rimefang_hare snowdrift_bison ice_mote berg_wyrm]
biome_plan :resonance_volcanic_tower, cycle: :resonance, order: 4,
  monsters: %i[salamander fire_drake]
biome_plan :resonance_prismatic_tower, cycle: :resonance, order: 5,
  monsters: %i[glass_lizard stormtick_imp ceiling_grudge prism_newt]

biome_plan :conflict_mines_tower, cycle: :conflict, order: 1,
  monsters: %i[pickaxe_goblin powder_rat drill_beetle]
biome_plan :conflict_industrial_tower, cycle: :conflict, order: 2,
  monsters: %i[mine_canary_revenant rust_loader]
biome_plan :conflict_trenches_tower, cycle: :conflict, order: 3,
  monsters: %i[rifle_hare trench_wolf grenadier_badger shield_bison smoke_crow]
biome_plan :conflict_ship_tower, cycle: :conflict, order: 4,
  monsters: %i[swordfish_duelist narwhal_gunner deck_kraken]
biome_plan :conflict_oceanside_tower, cycle: :conflict, order: 5,
  monsters: %i[bilge_eel]

biome_plan :singularity_cyber_jungle_tower, cycle: :singularity, order: 1,
  monsters: %i[chrome_gecko packet_snake holo_tarantula neon_orchid]
biome_plan :singularity_data_caves_tower, cycle: :singularity, order: 2,
  monsters: %i[cache_bat kernel_grudge fork_bomb_imp segfault_loader]
biome_plan :singularity_glass_desert_tower, cycle: :singularity, order: 3,
  monsters: %i[glass_scorpion]
biome_plan :singularity_orbital_tundra_tower, cycle: :singularity, order: 4,
  monsters: %i[orbital_yeti]
biome_plan :singularity_null_ocean_tower, cycle: :singularity, order: 5,
  monsters: %i[null_kraken blue_screen_wisp starfire_anomaly null_mote]
