class_name LevelDefinition
extends Resource

## Data-driven layout, palette, atmosphere, hazards, and spawns for an arena wave.

@export var level_name: String = "Skyline Classic"
@export var atmosphere_theme: StringName = &"day"
@export var sky_top_color: Color = Color(0.14, 0.44, 0.85)
@export var sky_bottom_color: Color = Color(0.58, 0.84, 0.99)
@export var platform_body_color: Color = Color(0.42, 0.27, 0.18)
@export var platform_top_color: Color = Color(0.24, 0.74, 0.36)
@export var platforms: Array[Rect2] = []
@export var flipper_positions: Array[Vector2] = []
@export var player_spawn: Vector2 = Vector2(72.0, 294.0)
@export var enemy_spawns: Array[Vector2] = []
@export var enemy_tiers: Array[int] = []
