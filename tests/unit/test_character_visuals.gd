extends GutTest


func test_player_expressions_lifecycle() -> void:
	var player_scene: PackedScene = load("res://src/entities/player/player.tscn") as PackedScene
	var player: Player = player_scene.instantiate() as Player
	add_child_autofree(player)
	player.set_physics_process(false)
	player.reset_for_spawn(Vector2(200.0, 150.0), false)

	var visual: PlayerVisual = player.get_node("Visual") as PlayerVisual
	assert_not_null(visual, "Player should have Visual node")

	# 1. HAPPY with 2 balloons at rest
	assert_eq(visual.balloon_count, 2)
	assert_eq(visual.current_expression, PlayerVisual.FaceExpression.HAPPY, "2 balloons idle should be HAPPY")

	# 2. EFFORT briefly on flap
	player._play_flap_squash()
	assert_gt(visual.flap_timer, 0.0, "Flap should set positive flap_timer")
	assert_eq(visual.current_expression, PlayerVisual.FaceExpression.EFFORT, "Flapping should show EFFORT expression")

	# Decay flap_timer back to HAPPY
	visual._process(0.25)
	assert_almost_eq(visual.flap_timer, 0.0, 0.001)
	assert_eq(visual.current_expression, PlayerVisual.FaceExpression.HAPPY, "Should return to HAPPY after flap ends")

	# 3. NERVOUS with 1 balloon
	player._on_balloon_popped(null, 1)
	assert_eq(visual.balloon_count, 1)
	assert_eq(visual.current_expression, PlayerVisual.FaceExpression.NERVOUS, "1 balloon should show NERVOUS expression")

	# 4. VICTORY on stomping an enemy balloon (~0.6s)
	player._on_balloon_stomped(null, Vector2(0.0, -140.0))
	assert_gt(visual.victory_timer, 0.0, "Stomping enemy balloon should start victory timer")
	assert_eq(visual.current_expression, PlayerVisual.FaceExpression.VICTORY, "Stomping enemy should show VICTORY")

	# After victory timer expires while still at 1 balloon, return to NERVOUS
	visual._process(0.65)
	assert_almost_eq(visual.victory_timer, 0.0, 0.001)
	assert_eq(visual.current_expression, PlayerVisual.FaceExpression.NERVOUS, "Should return to NERVOUS at 1 balloon after VICTORY")

	# 5. VICTORY via EventBus.enemy_defeated when attacker == player (and ignored for other attackers)
	var other_attacker: Node = Node.new()
	add_child_autofree(other_attacker)
	EventBus.enemy_defeated.emit(null, other_attacker, 500)
	assert_eq(visual.current_expression, PlayerVisual.FaceExpression.NERVOUS, "Other attacker defeating enemy must not trigger VICTORY")

	EventBus.enemy_defeated.emit(null, player, 500)
	assert_eq(visual.current_expression, PlayerVisual.FaceExpression.VICTORY, "Player defeating enemy via EventBus must trigger VICTORY")

	# 6. PANIC at 0 balloons (overrides VICTORY)
	player._on_balloon_popped(null, 0)
	assert_eq(visual.balloon_count, 0)
	assert_eq(visual.current_expression, PlayerVisual.FaceExpression.PANIC, "0 balloons must immediately show PANIC")


func test_player_disconnects_eventbus_on_exit_tree() -> void:
	var player_scene: PackedScene = load("res://src/entities/player/player.tscn") as PackedScene
	var player: Player = player_scene.instantiate() as Player
	add_child(player)
	player.set_physics_process(false)
	assert_true(EventBus.enemy_defeated.is_connected(player._on_enemy_defeated), "Player should connect enemy_defeated in _ready")

	remove_child(player)
	assert_false(EventBus.enemy_defeated.is_connected(player._on_enemy_defeated), "Player must disconnect enemy_defeated in _exit_tree")
	player.free()


func test_player_visual_sync_from_mirrors_all_fields() -> void:
	var src: PlayerVisual = PlayerVisual.new()
	var dst: PlayerVisual = PlayerVisual.new()
	add_child_autofree(src)
	add_child_autofree(dst)

	src.player_index = 2
	src.balloon_count = 1
	src.facing_dir = -1.0
	src.flap_timer = 0.12
	src.victory_timer = 0.45
	src.anim_time = 3.75
	src.is_invulnerable = true
	src.velocity = Vector2(92.0, -64.0)
	src.scarf_sway = Vector2(-10.5, 4.2)
	src.update_expression()

	dst.sync_from(src)

	assert_eq(dst.player_index, src.player_index)
	assert_eq(dst.balloon_count, src.balloon_count)
	assert_almost_eq(dst.facing_dir, src.facing_dir, 0.001)
	assert_almost_eq(dst.flap_timer, src.flap_timer, 0.001)
	assert_almost_eq(dst.victory_timer, src.victory_timer, 0.001)
	assert_almost_eq(dst.anim_time, src.anim_time, 0.001)
	assert_eq(dst.is_invulnerable, src.is_invulnerable)
	assert_eq(dst.velocity, src.velocity)
	assert_eq(dst.scarf_sway, src.scarf_sway)
	assert_eq(dst.current_expression, src.current_expression)


func test_enemy_configure_tier_and_palettes() -> void:
	var enemy_scene: PackedScene = load("res://src/entities/enemy/enemy.tscn") as PackedScene
	var custom_cfg: FlightConfig = FlightConfig.new()
	custom_cfg.max_horizontal_speed_one = 135.0
	custom_cfg.inflate_duration_sec = 0.9

	# Configure BEFORE add_child (pre-ready path used by spawners)
	var pre_enemy: Enemy = enemy_scene.instantiate() as Enemy
	pre_enemy.configure_tier(3, custom_cfg)
	add_child_autofree(pre_enemy)
	pre_enemy.set_physics_process(false)

	var pre_vis: EnemyVisual = pre_enemy.get_node("Visual") as EnemyVisual
	var pre_mir: EnemyVisual = pre_enemy.get_node("MirrorVisual") as EnemyVisual
	var pre_motor: FlightMotor2D = pre_enemy.get_node("FlightMotor2D") as FlightMotor2D
	var pre_feet: FeetHitbox = pre_enemy.get_node("FeetHitbox") as FeetHitbox

	assert_eq(pre_enemy.tier, 3)
	assert_eq(pre_vis.tier, 3, "Pre-ready configure_tier should apply to Visual in _ready")
	assert_eq(pre_mir.tier, 3, "Pre-ready configure_tier should apply to MirrorVisual in _ready")
	assert_eq(pre_enemy.flight_config, custom_cfg)
	assert_eq(pre_motor.config, custom_cfg)
	assert_eq(pre_feet.flight_config, custom_cfg)

	# Configure AFTER add_child across tiers 1, 2, 3 and clamping
	var post_enemy: Enemy = enemy_scene.instantiate() as Enemy
	add_child_autofree(post_enemy)
	post_enemy.set_physics_process(false)
	var post_vis: EnemyVisual = post_enemy.get_node("Visual") as EnemyVisual
	var post_mir: EnemyVisual = post_enemy.get_node("MirrorVisual") as EnemyVisual

	post_enemy.configure_tier(1)
	var body_t1: Color = post_vis.get_body_color()
	var balloon_t1: Color = post_vis.get_balloon_color()
	assert_eq(post_enemy.tier, 1)
	assert_eq(post_vis.tier, 1)
	assert_eq(post_mir.tier, 1)

	post_enemy.configure_tier(2, custom_cfg)
	var body_t2: Color = post_vis.get_body_color()
	var balloon_t2: Color = post_vis.get_balloon_color()
	assert_eq(post_enemy.tier, 2)
	assert_eq(post_vis.tier, 2)
	assert_eq(post_mir.tier, 2)
	assert_eq((post_enemy.get_node("FlightMotor2D") as FlightMotor2D).config, custom_cfg)

	post_enemy.configure_tier(99)
	var body_t3: Color = post_vis.get_body_color()
	var balloon_t3: Color = post_vis.get_balloon_color()
	assert_eq(post_enemy.tier, 3, "Tier > 3 must clamp to 3")
	assert_eq(post_vis.tier, 3)
	assert_eq(post_mir.tier, 3)

	post_enemy.configure_tier(-5)
	assert_eq(post_enemy.tier, 1, "Tier < 1 must clamp to 1")

	assert_ne(body_t1, body_t2, "Tier 1 and Tier 2 body colors must differ")
	assert_ne(body_t2, body_t3, "Tier 2 and Tier 3 body colors must differ")
	assert_ne(body_t1, body_t3, "Tier 1 and Tier 3 body colors must differ")
	assert_ne(balloon_t1, balloon_t2, "Tier 1 and Tier 2 balloon colors must differ")
	assert_ne(balloon_t2, balloon_t3, "Tier 2 and Tier 3 balloon colors must differ")
	assert_ne(balloon_t1, balloon_t3, "Tier 1 and Tier 3 balloon colors must differ")


func test_enemy_all_five_fsm_states_and_mirror_sync() -> void:
	var enemy_scene: PackedScene = load("res://src/entities/enemy/enemy.tscn") as PackedScene
	var enemy: Enemy = enemy_scene.instantiate() as Enemy
	enemy.configure_tier(2)
	add_child_autofree(enemy)
	enemy.set_physics_process(false)

	var visual: EnemyVisual = enemy.get_node("Visual") as EnemyVisual
	var mirror: EnemyVisual = enemy.get_node("MirrorVisual") as EnemyVisual
	var wrap: ScreenWrap2D = enemy.get_node("ScreenWrap2D") as ScreenWrap2D

	var states: Array[Enemy.State] = [
		Enemy.State.INFLATE,
		Enemy.State.FLY,
		Enemy.State.PARACHUTE,
		Enemy.State.LANDED,
		Enemy.State.DEFEATED,
	]
	var expected_names: Array[StringName] = [
		&"INFLATE",
		&"FLY",
		&"PARACHUTE",
		&"LANDED",
		&"DEFEATED",
	]

	enemy.global_position = Vector2(6.0, 140.0)
	visual.facing_dir = -1.0
	visual.flap_timer = 0.14
	visual.velocity = Vector2(-55.0, 28.0)

	for i: int in range(states.size()):
		enemy._enter_state(states[i])
		visual.inflate_progress = 0.65 if states[i] == Enemy.State.INFLATE else 1.0
		visual.anim_time = 1.2 + float(i) * 0.5
		wrap.update_wrap(enemy, visual, mirror)

		assert_eq(visual.state_name, expected_names[i], "EnemyVisual must reflect FSM state %s" % String(expected_names[i]))
		assert_true(mirror.visible, "MirrorVisual should be visible near left edge")
		assert_eq(mirror.tier, visual.tier)
		assert_eq(mirror.state_name, visual.state_name)
		assert_almost_eq(mirror.inflate_progress, visual.inflate_progress, 0.001)
		assert_almost_eq(mirror.facing_dir, visual.facing_dir, 0.001)
		assert_almost_eq(mirror.anim_time, visual.anim_time, 0.001)
		assert_almost_eq(mirror.flap_timer, visual.flap_timer, 0.001)
		assert_eq(mirror.velocity, visual.velocity)


func test_player_scarf_reacts_to_velocity_and_screen_wrap_mirrors() -> void:
	var player_scene: PackedScene = load("res://src/entities/player/player.tscn") as PackedScene
	var player: Player = player_scene.instantiate() as Player
	add_child_autofree(player)
	player.set_physics_process(false)
	player.reset_for_spawn(Vector2(6.0, 140.0), false)

	var visual: PlayerVisual = player.get_node("Visual") as PlayerVisual
	var mirror: PlayerVisual = player.get_node("MirrorVisual") as PlayerVisual
	var wrap: ScreenWrap2D = player.get_node("ScreenWrap2D") as ScreenWrap2D

	# Moving right & falling should push scarf left and upward
	visual.facing_dir = 1.0
	visual.velocity = Vector2(120.0, 140.0)
	for _i: int in range(15):
		visual._process(0.05)
	assert_lt(visual.scarf_sway.x, -8.0, "Moving right should trail scarf to the left")
	assert_lt(visual.scarf_sway.y, 0.0, "Falling downward should lift scarf upward")

	# Moving left & rising should push scarf right and downward
	visual.facing_dir = -1.0
	visual.velocity = Vector2(-120.0, -110.0)
	for _i: int in range(15):
		visual._process(0.05)
	assert_gt(visual.scarf_sway.x, 8.0, "Moving left should trail scarf to the right")
	assert_gt(visual.scarf_sway.y, 2.0, "Rising upward should trail scarf downward")

	# ScreenWrap2D near left edge should activate and sync MirrorVisual
	visual.balloon_count = 1
	wrap.update_wrap(player, visual, mirror)
	assert_true(mirror.visible, "Player MirrorVisual should be visible near screen edge")
	assert_eq(mirror.current_expression, PlayerVisual.FaceExpression.NERVOUS)
	assert_eq(mirror.velocity, visual.velocity)
	assert_eq(mirror.scarf_sway, visual.scarf_sway)

	# Exercise redraw across all expressions & tiers with zero errors
	for expr_count: int in [2, 1, 0]:
		visual.balloon_count = expr_count
		visual.queue_redraw()
		await wait_process_frames(1)

