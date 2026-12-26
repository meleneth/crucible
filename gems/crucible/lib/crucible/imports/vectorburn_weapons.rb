defaults capacity: 100.0, cost: 20.0, recovery: 12.0, ranks: 4

weapon :Missile do
  hostile count: ->(rank, power) { rank >= 3 ? 2 : 1 },
    damage: 0.55,
    speed: 8.0,
    cooldown: 1.45,
    spread: 0.22,
    lifetime: 4.0,
    turn_rate: 1.1,
    blast: 0.65,
    cost: 28,
    recovery: 22
  friendly count: ->(rank, power) { 2+rank },
    damage: ->(rank, power) { 12.0+(4.0*power) },
    speed: 19.0,
    cooldown: 0.20,
    spread: 0.19,
    lifetime: 3.0,
    turn_rate: 5.5,
    blast: ->(rank, power) { 2.0+(0.25*power) },
    cost: 18,
    recovery: 3.5
end

weapon :Volley do
  hostile count: ->(rank, power) { 9+(rank*2) },
    damage: 0.35,
    speed: 8.0,
    cooldown: 0.90,
    spread: 0.13,
    lifetime: 4.0,
    cost: 25,
    recovery: 28
  friendly count: ->(rank, power) { 15+(rank*4) },
    damage: ->(rank, power) { 1.5+(power*0.4) },
    speed: 24.0,
    cooldown: 0.16,
    spread: 0.065,
    lifetime: 1.6,
    cost: 14,
    recovery: 4.5
end

weapon :Orbit do
  hostile count: ->(rank, power) { 2+rank },
    damage: 0.6,
    cooldown: 1.5,
    lifetime: 5.0,
    turn_rate: 2.0,
    orbit_radius: 1.15,
    cost: 30,
    recovery: 30
  friendly count: ->(rank, power) { 3+rank },
    damage: ->(rank, power) { 3.0+power },
    cooldown: 0.35,
    lifetime: 5.5,
    turn_rate: 3.3,
    orbit_radius: ->(rank, power) { 1.35+(0.12*power) },
    cost: 25,
    recovery: 4.0
end

weapon :HeavyOrbit do
  hostile count: ->(rank, power) { 2+rank },
    damage: 0.9,
    cooldown: 2.0,
    lifetime: 6,
    turn_rate: 1.3,
    orbit_radius: 1.85,
    cost: 35,
    recovery: 25
  friendly count: ->(rank, power) { 5+rank },
    damage: ->(rank, power) { 6+(2*power) },
    cooldown: 0.45,
    lifetime: 7,
    turn_rate: 2.1,
    orbit_radius: ->(rank, power) { 2.1+(0.15*power) },
    cost: 32,
    recovery: 3.5
end

weapon :Swarm do
  hostile count: ->(rank, power) { 3+rank },
    damage: 0.25,
    speed: 9,
    cooldown: 1.65,
    spread: 0.25,
    lifetime: 4,
    turn_rate: 1.9,
    blast: 0.4,
    cost: 35,
    recovery: 24
  friendly count: ->(rank, power) { 8+(rank*2) },
    damage: ->(rank, power) { 4+power },
    speed: 23,
    cooldown: 0.24,
    spread: 0.17,
    lifetime: 3,
    turn_rate: 7,
    blast: 0.85,
    cost: 22,
    recovery: 4.0
end

weapon :Nova do
  hostile count: ->(rank, power) { 18+(rank*3) },
    damage: 0.45,
    speed: 7,
    cooldown: 0.95,
    lifetime: 4,
    cost: 25,
    recovery: 26
  friendly count: ->(rank, power) { 20+(rank*4) },
    damage: ->(rank, power) { 2+power },
    speed: 17,
    cooldown: 0.23,
    lifetime: 2,
    cost: 24,
    recovery: 4.5
end

weapon :Lance do
  hostile count: 3,
    damage: 0.55,
    speed: 12,
    cooldown: 1.15,
    spread: 0.035,
    lifetime: 2,
    cost: 30,
    recovery: 22
  friendly count: ->(rank, power) { 3+rank },
    damage: ->(rank, power) { 8+(power*3) },
    speed: 65,
    cooldown: 0.12,
    spread: 0.025,
    lifetime: 0.8,
    cost: 13,
    recovery: 4.0
end

