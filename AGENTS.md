# AGENTS.md — Balloon Fight Remix

Strict engineering rules and runtime paths for autonomous and human contributors.

## 1. Local Godot 4 Toolchain (Windows)
- **Version:** `4.8.stable.official.6b1d9928d` (`4.8`)
- **Console Binary (Headless/CI):** `C:\Users\ETCON-OPE\AppData\Local\Programs\Godot4\Godot_v4.8-stable_win64_console.exe`
- **GUI Binary (Playtest):** `C:\Users\ETCON-OPE\AppData\Local\Programs\Godot4\Godot_v4.8-stable_win64.exe`
- Always run CLI checks with `--headless --path .` using the `_console.exe` binary. Never commit binaries into the repository.

## 2. Frozen Technical Contracts
- **Base Viewport:** `640x360`, `stretch/mode="canvas_items"`, `stretch/aspect="keep"`, default texture filter `Nearest` (`0`), 60 Hz physics ticks.
- **Frozen File:** `project.godot` (layers, autoloads, input actions, display settings). Do not alter Physics Layers 1–7 or Autoload names without updating `ARCHITECTURE.md`.
- **Strict Typed GDScript:**
  - Every variable, parameter, and return type must be explicitly typed (`var x: float = 0.0`, `func foo(a: int) -> void:`).
  - Never use `:=` on `Variant`-returning calls (`instantiate()`, `load()`, `get_node()`, untyped Array/Dictionary indexing); use explicit type annotations (`var node: Player = scene.instantiate() as Player`).
- **Kinematic Physics Only:** `RigidBody2D` is strictly forbidden for players or enemies. Use `CharacterBody2D` driven by `FlightMotor2D` (`src/components/flight_motor_2d.gd`) and `FlightConfig` (`.tres`).
- **No Hardcoded Tuning Constants:** All gravity, flap impulse, speed, drag, bounce, and AI/inflate timings live in `FlightConfig` `.tres` resources under `src/resources/presets/`.
- **EventBus Decoupling:** Cross-system communication (combat, hazards, scoring, wave state, HUD) must pass through the `EventBus` autoload (`src/autoload/event_bus.gd`).

## 3. Frozen Physics Layers (2D Physics, Layers 1–7)
| Layer | Bit Value | Name | Usage |
| :--- | :--- | :--- | :--- |
| 1 | 1 | `world` | Platforms, islands, ceiling |
| 2 | 2 | `player_body` | Player `CharacterBody2D` & body-to-body bounces |
| 3 | 4 | `player_balloons` | Player `BalloonHurtbox` (`Area2D` above head) |
| 4 | 8 | `player_feet` | Player `FeetHitbox` (`Area2D` at feet) |
| 5 | 16 | `enemy_body` | Enemy `CharacterBody2D` (fly, parachute, landed) |
| 6 | 32 | `enemy_balloons` | Enemy `BalloonHurtbox` (`Area2D` above head) |
| 7 | 64 | `hazards` | Water surface kill zone, giant fish hover trigger |

## 4. EventBus Signal Contracts
- `balloon_popped(victim: Node, attacker: Node, remaining_balloons: int)`
- `player_died(player: Node, cause: String)`
- `enemy_defeated(enemy: Node, attacker: Node, points: int)`
- `enemy_state_changed(enemy: Node, old_state: StringName, new_state: StringName)`
- `score_changed(new_score: int, delta_points: int)`
- `lives_changed(new_lives: int)`
- `wave_cleared(wave_number: int)`
- `hazard_triggered(hazard_type: StringName, target: Node, world_position: Vector2)`
- `game_over(final_score: int)`

## 5. Verification Commands (PowerShell)
- **Import / Cache `class_name`s:**
  ```powershell
  & "C:\Users\ETCON-OPE\AppData\Local\Programs\Godot4\Godot_v4.8-stable_win64_console.exe" --headless --path . --import
  ```
- **Headless Parse & Boot Check:**
  ```powershell
  & "C:\Users\ETCON-OPE\AppData\Local\Programs\Godot4\Godot_v4.8-stable_win64_console.exe" --headless --path . --quit
  ```
- **Run Headless Tests (GUT v9.6.1):**
  ```powershell
  & "C:\Users\ETCON-OPE\AppData\Local\Programs\Godot4\Godot_v4.8-stable_win64_console.exe" --headless --path . -s res://addons/gut/gut_cmdln.gd -gdir=res://tests -ginclude_subdirs -gexit
  ```
