# ARCHITECTURE.md — Balloon Fight Remix

## 1. Directory Structure
```text
juego/
├── project.godot
├── AGENTS.md
├── ARCHITECTURE.md
├── README.md
├── session-context.c.md
├── src/
│   ├── autoload/
│   │   ├── event_bus.gd         # Global typed signal bus
│   │   └── game_manager.gd      # Score, lives, wave progression, game over
│   ├── resources/
│   │   ├── flight_config.gd     # FlightConfig Resource schema
│   │   └── presets/
│   │       ├── player_flight.tres
│   │       └── enemy_tier1.tres
│   ├── components/
│   │   ├── flight_motor_2d.gd   # Pure kinematic flight, drag, bounce math
│   │   ├── screen_wrap_2d.gd    # Horizontal wrap [0, 640] + mirror visual sync
│   │   ├── balloon_hurtbox.gd   # Vulnerable upper Area2D
│   │   └── feet_hitbox.gd       # Attacking lower Area2D + stomp bounce
│   ├── entities/
│   │   ├── player/              # Player CharacterBody2D + procedural visuals
│   │   ├── enemy/               # Enemy CharacterBody2D + FSM + procedural visuals
│   │   └── hazards/             # WaterZone + Giant Fish trigger
│   ├── modes/
│   │   └── classic_arena/       # Phase 1 classic arena, platforms, wave spawner
│   └── ui/
│       └── hud.gd / hud.tscn    # Score, lives, wave, banners via EventBus
└── tests/
    ├── unit/                    # Physics, screen wrap, combat zone unit tests
    └── integration/             # Classic arena headless simulation tests
```

## 2. Layer Responsibilities
- **Autoloads (`src/autoload/`):** `EventBus` decouples emitters from listeners. `GameManager` tracks global session state (`score`, `lives`, `current_wave`, `remaining_enemies`, `is_game_over`).
- **Resources (`src/resources/`):** `FlightConfig` holds all physics, flap, bounce, and state-timing constants in `.tres` files.
- **Components (`src/components/`):** Composable nodes and pure static functions shared by `Player` and `Enemy` so physics and combat rules are never duplicated.
- **Entities (`src/entities/`):** `Player`, `Enemy`, and `WaterZone` assemble components + procedural `_draw()` visuals.
- **Modes & UI (`src/modes/`, `src/ui/`):** `ClassicArena` orchestrates level geometry, spawning, and restarts. `HUD` listens exclusively to `EventBus`.

## 3. Kinematic Flight Contract (2 vs 1 vs 0 Balloons)
- **2 Balloons:** Lowest gravity (`180`), strongest flap (`-115`), highest upward cap (`-195`), highest horizontal speed (`145`), slowest terminal fall (`165`).
- **1 Balloon:** Heavier gravity (`260`), weaker flap (`-90`), lower upward cap (`-155`), lower horizontal speed (`120`), faster terminal fall (`220`).
- **0 Balloons:** Flapping disabled, heavy gravity (`680`), falls through platforms (`collision_mask = 0`) until entering `WaterZone` or leaving the bottom of the arena.
- **Body-to-Body Bounce:** Elastic restitution (`0.85`) with a minimum separation speed (`130`) along the collision normal.
- **Stomp Bounce:** Popping an enemy balloon via `FeetHitbox` enforces upward bounce (`stomp_bounce_impulse = -140`).

## 4. ScreenWrap2D & Mirror Rendering
- Arena width is `640.0` px. Crossing `x < 0` wraps to `x + 640`; crossing `x >= 640` wraps to `x - 640`.
- Within `edge_margin` (`20.0` px) of either edge, `ScreenWrap2D` activates a secondary `MirrorVisual` node offset by `+640` (near left edge) or `-640` (near right edge) and synced to the primary visual state so entities wrap seamlessly without visual popping.

## 5. Enemy State Machine
```text
INFLATE --(timer: inflate_duration_sec)--> FLY
  ^                                         |
  | (timer: landed_reinflate_delay_sec)     | (balloon popped)
  |                                         v
LANDED <---(is_on_floor)---------------- PARACHUTE
  |                                         |
  +--------(player body contact)------------+---> DEFEATED
  (INFLATE also transitions to DEFEATED on player body contact)
```
- **Vulnerable Hurtbox:** Active only during `FLY`.
- **Points:** `500` when defeated in `INFLATE` or `LANDED`; `750` when kicked mid-air in `PARACHUTE`.

## 6. Water & Giant Fish Hazard
- `SurfaceKillArea` (`Layer 7`) along the bottom water line defeats 0-balloon or submerged entities and emits `EventBus.hazard_triggered(&"water_splash", ...)`.
- `FishHoverArea` (`Layer 7`) over the open water gap tracks entity dwell time; exceeding the hover threshold triggers a Giant Fish lunge (`EventBus.hazard_triggered(&"giant_fish", ...)`) that catches entities remaining in the zone at apex.
