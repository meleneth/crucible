require_relative "../tools/compile_level"

Vectorburn::Levels.level :first_contact do
  seed 42
  asteroids count: 0
  duration seconds: 600
  boss at: 35_400

  transit_ranges = [[60, 90], [180, 225], [330, 375], [510, 555]]
  transit_ranges.each_with_index do |(start_time, end_time), index|
    transit from: start_time, to: end_time, scroll_speed: 18 + index * 4,
      hazard_speed: 28 + index * 8, cadence_ticks: 32 - index * 4
  end
  in_transit = ->(seconds) { transit_ranges.any? { |start_time, end_time| seconds >= start_time - 3 && seconds < end_time } }
  # Convert encounter clock to world position, including the extra transit distance.
  world_x = ->(seconds) do
    seconds * 1.6 + transit_ranges.each_with_index.sum do |(start_time, end_time), index|
      ([seconds, end_time].min - start_time).clamp(0, end_time - start_time) * (18 + index * 4 - 1.6)
    end
  end

  # Formation liveries identify combat difficulty, not individual ships.
  difficulty_tiers 0 => 1, 9_000 => 2, 18_000 => 3, 27_000 => 4

  # The opening corridor exposes both walls immediately. Later arenas open
  # vertically so the camera and environmental boundaries matter in combat.
  section from: -20, to: 40, floor: -4.8, ceiling: 4.8
  section from: 40, to: 75, floor: -12, ceiling: 13,
    far_parallax: 0.12, near_parallax: 0.6
  section from: 75, to: 105, floor: -6.2, ceiling: 6.2,
    far_parallax: 0.20, near_parallax: 0.65
  section from: 105, to: 155, floor: -15, ceiling: 17,
    far_parallax: 0.08, near_parallax: 0.48
  section from: 155, to: 240, floor: -5.3, ceiling: 7.5
  section from: 240, to: 480, floor: -11, ceiling: 12
  section from: 480, to: 720, floor: -7, ceiling: 9
  section from: 720, to: 5000, floor: -12, ceiling: 13,
    far_parallax: 0.18, near_parallax: 0.68

  enemy :scout do
    health 3
    speed 2.5
    default_behavior :pursue
  end

  enemy :sentinel do
    shields 8
    health 8
    speed 1.0
    default_behavior :patrol
  end

  # Stationary railgun calibration targets: ~3, 6, and 12 seconds
  # of sustained unboosted firing at the baseline 0.12s cadence.
  enemy :bulwark do
    health 24
    speed 0
    size 0.85
    default_behavior :patrol
  end

  enemy :bastion do
    shields 24
    health 48
    speed 0
    size 1.1
    default_behavior :patrol
  end

  enemy :leviathan do
    health 96
    speed 0
    size 1.45
    default_behavior :patrol
  end

  enemy :interceptor do
    special_weapon :lance
    health 4
    speed 4.4
    size 0.35
    default_behavior :pursue
  end

  enemy :skimmer do
    health 5
    speed 3.1
    size 0.48
    default_behavior :patrol
  end

  enemy :guardian do
    special_weapon :volley
    shields 12
    health 14
    speed 0.8
    size 0.72
    default_behavior :patrol
  end

  # Six new tactical movement profiles.
  enemy :wasp do
    special_weapon :swarm
    health 4
    speed 3.8
    size 0.32
    default_behavior :zigzag
  end

  enemy :manta do
    special_weapon :heavy_orbit
    shields 4
    health 7
    speed 2.6
    size 0.62
    default_behavior :swoop
  end

  enemy :satellite do
    special_weapon :orbit
    shields 7
    health 6
    speed 3.5
    size 0.42
    default_behavior :orbit
  end

  enemy :harrier do
    special_weapon :volley
    shields 5
    health 5
    speed 3.1
    size 0.40
    default_behavior :kite
  end

  enemy :lancer do
    special_weapon :missile
    health 10
    speed 3.0
    size 0.54
    default_behavior :charge
  end

  enemy :pincer do
    special_weapon :nova
    health 6
    speed 3.7
    size 0.44
    default_behavior :flank
  end

  # Heavy barges travel a fixed westward lane until damaged below 60% HP.
  # The next 1.4 seconds is an invulnerable, color-shifting body charge.
  enemy :juggernaut do
    health 30
    speed 2.0
    size 1.15
    default_behavior :ram
  end

  enemy :ambusher do
    health 5
    speed 3.5
    default_behavior :pursue
  end

  # Absolute world coordinates are derived from the encounter clock.
  # First minute: one mechanic at a time. No incidental asteroid clutter.
  encounter = lambda do |seconds, kind, count, center, spacing: 0.8, stagger: 12, group: nil|
    next if in_transit.call(seconds)
    tick = (seconds * 60).round
    count.times do |index|
      spawn kind, at: tick + index * stagger,
        x: 9 + world_x.call(seconds) + index * 0.65,
        y: center + (index - (count - 1) / 2.0) * spacing,
        heading: 3.14159, group: group || :"wave_#{tick}_#{kind}"
    end
  end
  flight_path :serpentine do
    curve seconds: 3, control1: [-3, 0], control2: [-5, 2], to: [-8, 2]
    curve seconds: 3, control1: [-3, 0], control2: [-5, -4], to: [-8, -2]
    curve seconds: 3, control1: [-3, 0], control2: [-5, 1], to: [-9, 0]
  end
  flight_path :switchback do
    curve seconds: 3, control1: [-3, 0], control2: [-6, 0], to: [-8, 0]
    curve seconds: 2, control1: [-1, 2], control2: [-2, 2], to: [-4, 2]
    curve seconds: 3, control1: [-3, 0], control2: [-5, -2], to: [-9, -2]
  end
  flight_path :hold_escape do
    curve seconds: 3, control1: [-3, 0], control2: [-5, 0], to: [-8, 0]
    curve seconds: 2, control1: [1, 1], control2: [2, 1], to: [3, 0]
    curve seconds: 2, control1: [-4, 0], control2: [-8, -1], to: [-14, 0], rolls: 1
  end
  supply = lambda do |seconds, kind, y=0|
    next if in_transit.call(seconds)
    path = { heal: :serpentine, rapid_fire: :switchback, shield: :hold_escape }.fetch(kind)
    carrier kind, at: (seconds * 60).round, x: world_x.call(seconds) + 2,
      y: y, duration: kind == :heal ? 0 : 9, path: path
  end

  encounter.call(3, :bulwark, 1, 0, group: :rail_trial)
  encounter.call(13, :sentinel, 1, 0, group: :shield_trial)
  # A slow, stationary nova emitter teaches capture before mixed threats.
  enemy :plasma_tutor do
    health 90
    speed 0
    size 0.75
    special_weapon :nova
    default_behavior :patrol
  end
  encounter.call(25, :plasma_tutor, 1, 0, group: :vacuum_trial)
  supply.call(35, :rapid_fire)
  encounter.call(40, :lancer, 1, 0, group: :missile_trial)
  encounter.call(50, :satellite, 1, 1.5, group: :orbital_trial)
  supply.call(54, :heal)
  encounter.call(58, :scout, 3, 0, spacing: 1.4)

  # Gradually compress formation gaps while increasing the mix of energy and metal.
  kinds = %i[scout skimmer pincer interceptor satellite harrier wasp manta guardian lancer ambusher]
  seconds = 65.0
  wave = 0
  while seconds < 586
    gap, count = case seconds
                 when 0...120 then [5.5, 3]
                 when 120...240 then [4.6, 4]
                 when 240...360 then [3.3, 5]
                 when 360...480 then [2.1, 6]
                 else [1.65, 7]
                 end
    kind = kinds[wave % kinds.length]
    center = [-2.0, 0.0, 2.0, -1.0, 1.0][wave % 5]
    encounter.call(seconds, kind, count + wave % 2, center, spacing: 0.75, stagger: 7)
    if seconds >= 90 && wave % 4 == 0
      encounter.call(seconds + 0.35, :pincer, 2, -center, spacing: 1.3, group: :"energy_#{wave}")
    end
    if seconds >= 180 && wave % 5 == 0
      encounter.call(seconds + 0.6, :pincer, 2, -center, group: :"crossfire_#{wave}")
    end
    if wave % 12 == 0 && !in_transit.call(seconds)
      spawn_edge :ambusher, at: (seconds*60).round, y: -2, group: :"edge_#{wave}"
    end
    seconds += gap
    wave += 1
  end
  [110, 220, 330, 440, 550].each_with_index do |seconds, formation|
    encounter.call(seconds, :juggernaut, 6, 0, spacing: 1.45, stagger: 3,
      group: :"juggernaut_#{formation}")
  end
  [145, 310, 495].each_with_index do |seconds, index|
    encounter.call(seconds, :leviathan, 1, 0, group: :"armor_#{index}")
  end
  (70..580).step(10).each_with_index do |seconds, index|
    kind = %i[rapid_fire heal shield heal][index % 4]
    supply.call(seconds, kind, [-1.5, 0, 1.5][index % 3])
  end
end
