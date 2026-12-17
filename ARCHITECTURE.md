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
│   │   ├── event_bus.gd              # Global typed signal bus (15 signals)
│   │   └── game_manager.gd           # Score, 1P/2P lives, modes, wave progression, SaveManager bridge
│   ├── resources/
│   │   ├── flight_config.gd          # FlightConfig Resource schema
│   │   ├── level_definition.gd       # LevelDefinition Resource schema
│   │   ├── levels/
│   │   │   └── level_catalog.gd      # 6 hand-crafted levels + infinite-loop wave escalation
│   │   └── presets/
│   │       ├── player_flight.tres
│   │       ├── enemy_tier1.tres
│   │       ├── enemy_tier2.tres
│   │       └── enemy_tier3.tres
│   ├── components/
│   │   ├── flight_motor_2d.gd        # Pure kinematic flight, drag, bounce math
│   │   ├── screen_wrap_2d.gd         # Horizontal wrap [0, 640] + mirror visual sync
│   │   ├── balloon_hurtbox.gd        # Vulnerable upper Area2D
│   │   ├── feet_hitbox.gd            # Attacking lower Area2D + stomp bounce
│   │   └── balloon_visual_2d.gd      # Shared glossy procedural balloon & swaying string renderer
│   ├── systems/
│   │   ├── vfx_manager.gd            # Particles, bubbles, screen-shake, wall-clock hitstop
│   │   ├── sfx_synthesizer.gd        # 10 procedural 16-bit mono AudioStreamWAV SFX + 6-player pool
│   │   └── save_manager.gd           # Local JSON high scores & 2P Friendly Pop persistence
│   ├── entities/
│   │   ├── player/                   # Player CharacterBody2D (P1/P2, Friendly Pop) + PlayerVisual
│   │   ├── enemy/                    # Enemy CharacterBody2D (3 tiers, FSM) + EnemyVisual
│   │   └── hazards/
│   │       ├── water_zone.gd/.tscn       # Water kill surface + 3-phase Giant Fish (IDLE/TELEGRAPH/LUNGE)
│   │       ├── flipper_bumper.gd         # Spinning arcade flipper bumper (Layer 7)
│   │       ├── storm_cloud.gd/.tscn      # Drifting upper-sky storm cloud + crackling bolt telegraph
│   │       └── lightning_spark.gd/.tscn  # Constant-speed bouncing electric orb hazard (Layer 7)
│   ├── modes/
│   │   ├── classic_arena/            # Multi-level 1P/2P Classic Arena, StormCloud, Bonus Stage flow
│   │   ├── bonus_stage/              # 20s 4-pipe Bonus Stage (20 balloons, +5000 PERFECT bonus)
│   │   └── balloon_trip/             # Endless horizontal-scrolling Balloon Trip + TripSpawner
│   └── ui/
│       ├── title_screen.gd/.tscn     # Main entry scene: mode select, Friendly Pop toggle, high scores
│       ├── hud.gd/.tscn              # EventBus-driven score, lives, wave, level name, banners
│       ├── pause_overlay.gd/.tscn    # Layer 20 PROCESS_MODE_ALWAYS pause menu (Esc/Resume/Restart/Title)
│       └── game_over_overlay.gd/.tscn # Layer 21 PROCESS_MODE_ALWAYS summary + NEW HIGH SCORE badge
└── tests/
    ├── unit/                         # Physics, wrap, combat, AI, visuals, juice/SFX, levels, hazards, modes, UI
    └── integration/                  # Classic Arena & Phase 3 end-to-end headless simulation tests
```

## 2. Layer Responsibilities
- **Autoloads (`src/autoload/`):**
  - `EventBus`: Decouples combat, hazards, audio/VFX, bonus stages, and UI flow via 15 typed signals.
  - `GameManager`: Tracks `GameMode` (`CLASSIC_1P`, `CLASSIC_2P`, `BALLOON_TRIP`), `score`, `score_p1`/`score_p2`, `lives`, `lives_p1`/`lives_p2`, `friendly_fire_pop`, `current_wave`, `remaining_enemies`, `is_game_over`, 3rd-wave bonus stage gating, and high-score persistence through `SaveManager`.
- **Resources (`src/resources/`):** `FlightConfig` holds all physics, flap, bounce, and AI/inflate timing constants in `.tres` files. `LevelDefinition` and `LevelCatalog` define 6 arenas (`Skyline Classic`, `Sunset Arch`, `Starlight Twin Towers`, `Cloud Citadel`, `Thunder Alley`, `Balloon Fortress`) with infinite loop escalation.
- **Components (`src/components/`):** Composable nodes and pure static functions shared by `Player`, `Enemy`, and extra modes so physics and combat rules are never duplicated.
- **Systems (`src/systems/`):**
  - `VFXManager`: EventBus-driven particle bursts, bubbles, camera shake, and wall-clock mini-hitstop (always restores `Engine.time_scale = 1.0`).
  - `SFXSynthesizer`: Generates 10 procedural 16-bit mono 22050 Hz `AudioStreamWAV` streams in memory (`flap`, `pop`, `bounce`, `inflate`, `splash`, `wave_clear`, `defeat`, `thunder`, `fish_leap`, `bonus_clear`) backed by a 6-player pool.
  - `SaveManager`: Persists `user://balloon_fight_scores.json` (`high_scores` per mode + `friendly_fire_pop` boolean) with injectable `save_path` for deterministic headless tests.
- **Entities (`src/entities/`):** `Player` (P1/P2 input prefixes, distinct P1 coral/yellow/cobalt vs P2 cyan/lime/violet palettes + micro `P1`/`P2` badge, toggleable Friendly Pop `FeetHitbox` mask `36` vs `32`), `Enemy` (3 tiers), `WaterZone` (3-phase Giant Fish), `FlipperBumper`, `StormCloud`, and `LightningSpark`.
- **Modes & UI (`src/modes/`, `src/ui/`):** `TitleScreen` (main entry scene), `ClassicArena` (1P/2P waves, StormCloud anti-stall timer, 3rd-wave `BonusStage` transition, `PauseOverlay`, `GameOverOverlay`), `BonusStage` (4 floor pipes, 20 balloons, 1P/2P co-op), and `BalloonTrip` (endless horizontal scroller with `TripSpawner` fairness invariant `>= 76 px` vertical gap, slow-mo bubbles, combo scoring, `PauseOverlay`, and `GameOverOverlay`).

## 3. Kinematic Flight Contract (2 vs 1 vs 0 Balloons)
- **2 Balloons:** Lowest gravity (`180`), strongest flap (`-115`), highest upward cap (`-195`), highest horizontal speed (`145`), slowest terminal fall (`165`).
- **1 Balloon:** Heavier gravity (`260`), weaker flap (`-90`), lower upward cap (`-155`), lower horizontal speed (`120`), faster terminal fall (`220`).
- **0 Balloons:** Flapping disabled, heavy gravity (`680`), falls through platforms (`collision_mask = 0`) until entering `WaterZone` or leaving the bottom of the arena.
- **Body-to-Body Bounce:** Elastic restitution (`0.85`) with a minimum separation speed (`130`) along the collision normal.
- **Stomp Bounce:** Popping a balloon via `FeetHitbox` enforces upward bounce (`stomp_bounce_impulse = -140`). In 2P co-op, `FeetHitbox` mask is `36` (`enemy_balloons | player_balloons`) when `friendly_fire_pop == true` and `32` (`enemy_balloons` only) when `false`.

## 4. ScreenWrap2D & Mirror Rendering
- Arena width is `640.0` px. Crossing `x < 0` wraps to `x + 640`; crossing `x >= 640` wraps to `x - 640`.
- Within `edge_margin` (`20.0` px) of either edge, `ScreenWrap2D` activates a secondary `MirrorVisual` node offset by `+640` (near left edge) or `-640` (near right edge) and synced via `sync_from(...)` so entities (including P1/P2 identity and expressions) wrap seamlessly without visual popping.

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

## 6. Hazards (WaterZone Giant Fish, StormCloud, LightningSpark, FlipperBumper)
- **`WaterZone` (`Layer 7`):**
  - `SurfaceKillArea`: Defeats submerged or 0-balloon entities and emits `EventBus.hazard_triggered(&"water_splash", ...)`.
  - `FishHoverArea` + Giant Fish 3-phase FSM (`IDLE -> TELEGRAPH -> LUNGE`): Hovering over open water triggers a `0.45s` agitated bubble/ripple telegraph (emitting `EventBus.fish_attack_started` and `EventBus.hazard_triggered(&"giant_fish", ...)`), followed by a `0.55s` snapping leap that catches targets still inside `FishHoverArea` within `38 px` horizontally at apex (`progress >= 0.45`), with breach and re-entry splash droplets.
- **`StormCloud` & `LightningSpark` (`Layer 7`):**
  - After `storm_cloud_delay_sec` (`25.0s`) on a wave, `ClassicArena` spawns a drifting upper-sky `StormCloud`.
  - `StormCloud` telegraphs with crackling veins and a flashing bolt (`1.2s`), aims a constant-speed `LightningSpark` toward the nearest alive player (capped by `max_active_sparks`), and emits `EventBus.lightning_spark_spawned` + `EventBus.hazard_triggered(&"lightning_spark", ...)`.
  - `LightningSpark` ricochets cleanly off arena bounds, ceiling, water, and world platforms, popping 1 player balloon on contact (or defeating a 0-balloon player) using deferred physics flags and invulnerability guards.
- **`FlipperBumper` (`Layer 7`):** Spinning arcade bumpers on mid/late waves that launch colliding `CharacterBody2D` entities away at high speed and emit `EventBus.body_bounced`.

## 7. Game Flow, Extra Modes & Runtime Safety
- **Entry Point:** `project.godot` boots into `res://src/ui/title_screen.tscn` (`1P CLASSIC`, `2P COOP`, `BALLOON TRIP`, persistent `2P FRIENDLY POP: ON/OFF`, and per-mode saved high scores).
- **3rd-Wave Bonus Stage:** Clearing Wave 3, 6, 9, ... in `ClassicArena` transitions cleanly to `BonusStage` (4 floor pipes launching 20 swaying balloons over 20s, `+300` pts/balloon, `+5000 PERFECT!` bonus for `20/20`, 1P/2P support) before carrying over the bonus score and advancing to Wave `N + 1`.
- **Balloon Trip:** Endless horizontal-scrolling mode (`68..155 px/s`) using `TripSpawner` (deterministic, guaranteed unobstructed vertical gap `>= 76.0 px`), combo bonus balloons (`100 + combo * 50`), slow-mo bonus bubbles (`2.5s`, `+300` pts), 2-balloon no-lives rules, and persistent `"balloon_trip"` high scores.
- **Pause & Game Over Safety:** `PauseOverlay` (`layer = 20`) and `GameOverOverlay` (`layer = 21`) both use `PROCESS_MODE_ALWAYS` and unconditionally restore `get_tree().paused = false` and `Engine.time_scale = 1.0` on unpause, restart, scene transition, and `_exit_tree()`.
