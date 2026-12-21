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


func test_scenery_backdrop_coverage_themes_scroll_and_slow_mo() -> void:
	var backdrop: SceneryBackdrop2D = SceneryBackdrop2D.new()
	add_child_autofree(backdrop)

	# Full ultrawide horizontal coverage bounds [-360, 1000]
	var bounds: Vector2 = backdrop.get_coverage_bounds()
	assert_almost_eq(bounds.x, -360.0, 0.001, "Coverage min X must be -360.0")
	assert_almost_eq(bounds.y, 1000.0, 0.001, "Coverage max X must be 1000.0")
	assert_almost_eq(SceneryBackdrop2D.COVERAGE_MIN_X, -360.0, 0.001)
	assert_almost_eq(SceneryBackdrop2D.COVERAGE_MAX_X, 1000.0, 0.001)

	# Configure from all 6 catalog levels (covering day, sunset, night, storm)
	var levels: Array[LevelDefinition] = LevelCatalog.get_all_levels()
	assert_eq(levels.size(), 6, "LevelCatalog should expose 6 levels")
	var seen_themes: Array[StringName] = []
	for lvl: LevelDefinition in levels:
		backdrop.configure_from_level(lvl)
		assert_eq(backdrop.get_theme(), lvl.atmosphere_theme)
		assert_eq(backdrop.get_sky_top_color(), lvl.sky_top_color)
		assert_eq(backdrop.get_sky_bottom_color(), lvl.sky_bottom_color)
		assert_true(backdrop.is_processing(), "Backdrop should process transform-only cloud drift across all themes")
		if lvl.atmosphere_theme == &"storm":
			assert_true(backdrop.are_rain_panels_visible(), "Storm theme should show rain panels")
		else:
			assert_false(backdrop.are_rain_panels_visible(), "Non-storm theme %s must hide rain panels" % String(lvl.atmosphere_theme))
		if not seen_themes.has(lvl.atmosphere_theme):
			seen_themes.append(lvl.atmosphere_theme)
		await wait_process_frames(1)

	assert_true(seen_themes.has(&"day"), "Catalog should exercise day theme")
	assert_true(seen_themes.has(&"sunset"), "Catalog should exercise sunset theme")
	assert_true(seen_themes.has(&"night"), "Catalog should exercise night theme")
	assert_true(seen_themes.has(&"storm"), "Catalog should exercise storm theme")

	# Null level fallback should remain safe
	backdrop.configure_from_level(null)
	assert_eq(backdrop.get_theme(), &"day")
	assert_true(backdrop.is_processing())
	assert_false(backdrop.are_rain_panels_visible())

	# Custom scrolling configuration, slow-mo tint, and zero-redraw drifting cloud strips verification
	backdrop.configure_custom(&"storm", Color(0.05, 0.08, 0.16), Color(0.12, 0.24, 0.30), true, false)
	assert_eq(backdrop.get_theme(), &"storm")
	assert_true(backdrop.is_scrolling())
	assert_true(backdrop.is_processing())
	assert_true(backdrop.are_rain_panels_visible())
	assert_false(backdrop.are_wrap_guides_visible(), "Wrap guide lines must never be shown")

	backdrop.set_scroll_offset(425.0)
	assert_almost_eq(backdrop.get_scroll_offset(), 425.0, 0.001)

	backdrop.set_slow_mo_tint(true)
	assert_true(backdrop.is_slow_mo_tint_active())

	# Even if caller calls set_wrap_guides_visible(true), wrap lines remain removed
	backdrop.set_wrap_guides_visible(true)
	assert_false(backdrop.are_wrap_guides_visible(), "Wrap guide lines must stay disabled even if setter is called")

	# Static sky, 2 drifting cloud strips (7 clouds total), and rain panels must NOT redraw during _process()
	assert_eq(backdrop.get_cloud_node_count(), 7, "Backdrop should render 7 well-distributed cumulus clouds")
	var cloud_strips: Array[Node2D] = backdrop.get_cloud_strip_nodes()
	assert_eq(cloud_strips.size(), 2, "Backdrop should separate clouds into 2 drifting parallax strips")
	await wait_process_frames(2)
	var static_draws_before: int = backdrop.get_static_draw_count()
	var clouds_draws_before: int = backdrop.get_clouds_draw_count()
	var rain_draws_before: int = backdrop.get_rain_draw_count()
	var far_x_before: float = cloud_strips[0].position.x
	var near_x_before: float = cloud_strips[1].position.x
	for _p: int in range(6):
		backdrop._process(0.1)
	await wait_process_frames(2)
	assert_ne(cloud_strips[0].position.x, far_x_before, "Far cloud strip must drift smoothly via position.x")
	assert_ne(cloud_strips[1].position.x, near_x_before, "Near cloud strip must drift smoothly via position.x")
	assert_gt(absf(cloud_strips[1].position.x - near_x_before), absf(cloud_strips[0].position.x - far_x_before), "Near cloud strip must move faster than far strip")
	assert_eq(backdrop.get_static_draw_count(), static_draws_before, "Static sky layer must not redraw during _process()")
	assert_eq(backdrop.get_clouds_draw_count(), clouds_draws_before, "Cloud strips must drift by transform with zero redraws")
	assert_eq(backdrop.get_rain_draw_count(), rain_draws_before, "Rain panels must scroll by transform with zero redraws")

	backdrop.set_slow_mo_tint(false)
	assert_false(backdrop.is_slow_mo_tint_active())
	await wait_process_frames(1)


func test_platform_visual_configuration_themes_and_zero_colliders() -> void:
	var plat_vis: PlatformVisual2D = PlatformVisual2D.new()
	add_child_autofree(plat_vis)

	# Null canvas safety for static helper
	PlatformVisual2D.draw_island_platform(null, Rect2(10.0, 100.0, 80.0, 16.0), Color.BROWN, Color.GREEN, &"day", 0)

	var sample_rects: Array[Rect2] = [
		Rect2(0.0, 316.0, 144.0, 24.0),
		Rect2(496.0, 316.0, 144.0, 24.0),
		Rect2(220.0, 224.0, 200.0, 18.0),
		Rect2(92.0, 128.0, 104.0, 16.0),
	]
	var themes: Array[StringName] = [&"day", &"sunset", &"night", &"storm"]
	var body_colors: Array[Color] = [
		Color(0.42, 0.27, 0.18),
		Color(0.46, 0.22, 0.20),
		Color(0.22, 0.25, 0.36),
		Color(0.74, 0.80, 0.88), # High-luminance marble/stone variant
	]
	var top_colors: Array[Color] = [
		Color(0.24, 0.74, 0.36),
		Color(0.94, 0.64, 0.30),
		Color(0.36, 0.72, 0.86),
		Color(0.28, 0.84, 0.92),
	]

	for i: int in range(themes.size()):
		plat_vis.configure_platforms(sample_rects, body_colors[i], top_colors[i], themes[i])
		assert_eq(plat_vis.get_platform_count(), sample_rects.size())
		assert_eq(plat_vis.get_theme(), themes[i])
		assert_eq(plat_vis.get_child_count(), 0, "PlatformVisual2D must stay visual-only with zero child colliders")
		await wait_process_frames(1)


func test_upgraded_character_art_expressions_tiers_and_water_coverage() -> void:
	# Exercise both P1 & P2 palettes and all 5 facial expressions through redraw
	var pv: PlayerVisual = PlayerVisual.new()
	add_child_autofree(pv)
	for p_idx: int in [1, 2]:
		pv.player_index = p_idx
		assert_eq(pv.get_badge_text(), "P1" if p_idx == 1 else "P2")
		pv.velocity = Vector2(95.0, -40.0)
		pv.facing_dir = 1.0 if p_idx == 1 else -1.0

		pv.balloon_count = 2
		pv.flap_timer = 0.0
		pv.victory_timer = 0.0
		assert_eq(pv.current_expression, PlayerVisual.FaceExpression.HAPPY)
		await wait_process_frames(1)

		pv.trigger_flap(0.16)
		assert_eq(pv.current_expression, PlayerVisual.FaceExpression.EFFORT)
		await wait_process_frames(1)

		pv.flap_timer = 0.0
		pv.balloon_count = 1
		assert_eq(pv.current_expression, PlayerVisual.FaceExpression.NERVOUS)
		await wait_process_frames(1)

		pv.trigger_victory(0.6)
		assert_eq(pv.current_expression, PlayerVisual.FaceExpression.VICTORY)
		await wait_process_frames(1)

		pv.balloon_count = 0
		assert_eq(pv.current_expression, PlayerVisual.FaceExpression.PANIC)
		await wait_process_frames(1)

	# Exercise all 3 EnemyVisual tiers across all 5 states & verify upgraded theme palettes
	var ev: EnemyVisual = EnemyVisual.new()
	add_child_autofree(ev)
	var states: Array[StringName] = [&"INFLATE", &"FLY", &"PARACHUTE", &"LANDED", &"DEFEATED"]
	for t: int in [1, 2, 3]:
		ev.tier = t
		ev.inflate_progress = 0.6
		for st: StringName in states:
			ev.state_name = st
			ev.facing_dir = -1.0 if (t == 2) else 1.0
			ev.queue_redraw()
			await wait_process_frames(1)

	# Tier 1 teal/green, Tier 2 crimson, Tier 3 purple-gold checks
	ev.tier = 1
	var t1_col: Color = ev.get_body_color()
	assert_gt(t1_col.g, t1_col.r, "Tier 1 scout should have teal/green dominant plumage")
	ev.tier = 2
	var t2_col: Color = ev.get_body_color()
	assert_gt(t2_col.r, t2_col.g, "Tier 2 ace should have crimson dominant plumage")
	ev.tier = 3
	var t3_col: Color = ev.get_body_color()
	assert_gt(t3_col.b, t3_col.g, "Tier 3 baron should have purple/violet dominant plumage")

	# WaterZone extended horizontal visual bounds
	assert_almost_eq(WaterZone.WATER_VISUAL_MIN_X, -360.0, 0.001)
	assert_almost_eq(WaterZone.WATER_VISUAL_MAX_X, 1000.0, 0.001)


func test_balloon_quantized_character_redraws_and_inactive_mirror() -> void:
	# 1. Static BalloonVisual2D child must NOT call queue_redraw() during floating movement
	var pv: PlayerVisual = PlayerVisual.new()
	add_child_autofree(pv)
	await wait_process_frames(2)

	var balloons: Array[BalloonVisual2D] = pv.get_balloon_nodes()
	assert_eq(balloons.size(), 2)
	var b1: BalloonVisual2D = balloons[0]
	var b_draws_before: int = b1.get_draw_count()
	assert_gte(b_draws_before, 1, "BalloonVisual2D should draw once initially")

	for _i: int in range(10):
		b1.apply_float_transform(Vector2(-6.4, -21.0), float(_i) * 0.05, 0.0, 2.5, 1.0)
	await wait_process_frames(2)
	assert_eq(b1.get_draw_count(), b_draws_before, "BalloonVisual2D must not redraw during GPU float transforms")

	# 2. PlayerVisual & EnemyVisual do NOT redraw when discrete pose key is unchanged
	pv.velocity = Vector2.ZERO
	pv.flap_timer = 0.0
	pv.victory_timer = 0.0
	pv.anim_time = 0.0
	pv.set_process(false)
	await wait_process_frames(2)
	var pv_draws_before: int = pv.get_draw_count()
	var key_before: int = pv.get_pose_key()
	pv._process(0.005)
	await wait_process_frames(2)
	assert_eq(pv.get_pose_key(), key_before, "Small dt step should keep discrete PlayerVisual pose key")
	assert_eq(pv.get_draw_count(), pv_draws_before, "PlayerVisual must not redraw when pose key is unchanged")

	var ev: EnemyVisual = EnemyVisual.new()
	ev.tier = 2
	ev.state_name = &"LANDED"
	add_child_autofree(ev)
	ev.set_process(false)
	await wait_process_frames(2)
	var ev_draws_before: int = ev.get_draw_count()
	var ev_key_before: int = ev.get_pose_key()
	for _j: int in range(6):
		ev._process(0.02)
	await wait_process_frames(2)
	assert_eq(ev.get_pose_key(), ev_key_before, "LANDED EnemyVisual pose key stays constant")
	assert_eq(ev.get_draw_count(), ev_draws_before, "EnemyVisual must not redraw when pose key is unchanged")

	# 3. MirrorVisual stays hidden, non-processing, and never redraws in arena center
	var player_scene: PackedScene = load("res://src/entities/player/player.tscn") as PackedScene
	var player: Player = player_scene.instantiate() as Player
	add_child_autofree(player)
	player.set_physics_process(false)
	player.reset_for_spawn(Vector2(320.0, 180.0), false)
	var mirror: PlayerVisual = player.get_node("MirrorVisual") as PlayerVisual
	var wrap: ScreenWrap2D = player.get_node("ScreenWrap2D") as ScreenWrap2D
	var visual: PlayerVisual = player.get_node("Visual") as PlayerVisual
	wrap.update_wrap(player, visual, mirror)
	await wait_process_frames(2)
	var mirror_draws_before: int = mirror.get_draw_count()
	assert_false(mirror.visible, "MirrorVisual must stay hidden in arena center")
	assert_false(mirror.is_processing(), "MirrorVisual must not run _process() in arena center")
	await wait_process_frames(3)
	assert_eq(mirror.get_draw_count(), mirror_draws_before, "Hidden MirrorVisual must not redraw")



