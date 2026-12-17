extends GutTest

const ENEMY_SCENE: PackedScene = preload("res://src/entities/enemy/enemy.tscn")
const PLAYER_SCENE: PackedScene = preload("res://src/entities/player/player.tscn")


func _spawn_pinned_player(pos: Vector2) -> Player:
	var player: Player = PLAYER_SCENE.instantiate() as Player
	player.add_to_group("players")
	add_child_autofree(player)
	player.set_physics_process(false)
	player.reset_for_spawn(pos, false)
	return player


func _spawn_flying_enemy(pos: Vector2, tier_id: int = 2) -> Enemy:
	var cfg_path: String = "res://src/resources/presets/enemy_tier%d.tres" % tier_id
	var cfg: FlightConfig = load(cfg_path) as FlightConfig
	var enemy: Enemy = ENEMY_SCENE.instantiate() as Enemy
	enemy.global_position = pos
	enemy.configure_tier(tier_id, cfg)
	add_child_autofree(enemy)
	enemy._enter_state(Enemy.State.FLY)
	return enemy


func test_enemy_descends_from_ceiling_to_pursue_low_player() -> void:
	var _player: Player = _spawn_pinned_player(Vector2(320.0, 260.0))
	var enemy: Enemy = _spawn_flying_enemy(Vector2(320.0, 24.0), 2)

	for i: int in range(180):
		await get_tree().physics_frame

	assert_eq(enemy.current_state, Enemy.State.FLY, "Enemy should remain in FLY state")
	assert_gt(enemy.global_position.y, 160.0, "Enemy near ceiling must descend below y=160 to pursue low player")


func test_enemy_respects_water_safe_y_and_recovers() -> void:
	var _player: Player = _spawn_pinned_player(Vector2(320.0, 325.0))
	var enemy: Enemy = _spawn_flying_enemy(Vector2(320.0, 282.0), 2)
	enemy.velocity = Vector2(0.0, 90.0)

	var max_y_seen: float = enemy.global_position.y
	for i: int in range(120):
		await get_tree().physics_frame
		max_y_seen = maxf(max_y_seen, enemy.global_position.y)

	assert_eq(enemy.current_state, Enemy.State.FLY, "Enemy should remain in FLY state")
	assert_lt(max_y_seen, 332.0, "Enemy must flap before touching water surface at y=336")
	assert_lt(enemy.global_position.y, enemy.flight_config.ai_water_safe_y + 18.0, "Enemy should recover near water_safe_y")


func test_wrapped_horizontal_shortest_path() -> void:
	assert_almost_eq(Enemy.compute_wrapped_delta_x(25.0, 615.0, 640.0), -50.0, 0.01)
	assert_almost_eq(Enemy.compute_wrapped_delta_x(615.0, 25.0, 640.0), 50.0, 0.01)
	assert_almost_eq(Enemy.compute_wrapped_delta_x(100.0, 250.0, 640.0), 150.0, 0.01)

	var _player: Player = _spawn_pinned_player(Vector2(615.0, 180.0))
	var enemy: Enemy = _spawn_flying_enemy(Vector2(25.0, 180.0), 3)

	for i: int in range(12):
		await get_tree().physics_frame

	assert_lt(enemy.velocity.x, 0.0, "Enemy at x=25 chasing player at x=615 should steer left across wrap edge")


func test_swoop_window_dives_toward_player() -> void:
	var _player: Player = _spawn_pinned_player(Vector2(300.0, 220.0))
	var enemy: Enemy = _spawn_flying_enemy(Vector2(315.0, 170.0), 2)

	var swoop_triggered: bool = false
	var max_y: float = enemy.global_position.y
	for i: int in range(45):
		await get_tree().physics_frame
		max_y = maxf(max_y, enemy.global_position.y)
		if enemy.is_swooping():
			swoop_triggered = true

	assert_true(swoop_triggered, "Enemy within horizontal swoop range and above player should enter swoop")
	assert_gt(max_y, 175.0, "Enemy should descend during swoop toward player balloons")


func test_platform_obstruction_evasion_routes_around_ledge() -> void:
	var _player: Player = _spawn_pinned_player(Vector2(320.0, 270.0))

	var platform: StaticBody2D = StaticBody2D.new()
	platform.position = Vector2(320.0, 180.0)
	platform.collision_layer = 1
	platform.collision_mask = 0
	var shape_node: CollisionShape2D = CollisionShape2D.new()
	var rect_shape: RectangleShape2D = RectangleShape2D.new()
	rect_shape.size = Vector2(120.0, 16.0)
	shape_node.shape = rect_shape
	platform.add_child(shape_node)
	add_child_autofree(platform)

	var enemy: Enemy = _spawn_flying_enemy(Vector2(345.0, 156.0), 2)
	var evaded: bool = false
	for i: int in range(150):
		await get_tree().physics_frame
		if enemy.is_evading_platform():
			evaded = true

	assert_true(evaded, "Enemy blocked above a platform should trigger horizontal evasion")
	assert_gt(enemy.global_position.y, 190.0, "Enemy should route around platform edge and descend below y=190")


func test_tier_ai_presets_differentiation() -> void:
	var t1: FlightConfig = load("res://src/resources/presets/enemy_tier1.tres") as FlightConfig
	var t2: FlightConfig = load("res://src/resources/presets/enemy_tier2.tres") as FlightConfig
	var t3: FlightConfig = load("res://src/resources/presets/enemy_tier3.tres") as FlightConfig

	assert_gt(t1.ai_altitude_hysteresis, t2.ai_altitude_hysteresis)
	assert_gt(t2.ai_altitude_hysteresis, t3.ai_altitude_hysteresis)
	assert_gt(t1.ai_swoop_cooldown_sec, t2.ai_swoop_cooldown_sec)
	assert_gt(t2.ai_swoop_cooldown_sec, t3.ai_swoop_cooldown_sec)
	assert_lt(t1.ai_lead_time_sec, t2.ai_lead_time_sec)
	assert_lt(t2.ai_lead_time_sec, t3.ai_lead_time_sec)
