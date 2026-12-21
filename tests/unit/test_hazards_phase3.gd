extends GutTest


func test_storm_cloud_telegraph_spawns_spark_aimed_at_player_and_enforces_cap() -> void:
	var cloud_scene: PackedScene = load("res://src/entities/hazards/storm_cloud.tscn") as PackedScene
	var player_scene: PackedScene = load("res://src/entities/player/player.tscn") as PackedScene
	assert_not_null(cloud_scene, "storm_cloud.tscn should load")

	var container: Node2D = Node2D.new()
	add_child_autofree(container)

	var player: Player = player_scene.instantiate() as Player
	player.add_to_group("players")
	container.add_child(player)
	player.set_physics_process(false)
	player.reset_for_spawn(Vector2(440.0, 260.0), false)

	var cloud: StormCloud = cloud_scene.instantiate() as StormCloud
	cloud.position = Vector2(200.0, 60.0)
	cloud.drift_speed = 0.0
	cloud.bob_amplitude = 0.0
	cloud.spawn_interval_sec = 99.0
	cloud.telegraph_duration_sec = 1.2
	cloud.max_active_sparks = 2
	cloud.spark_speed = 115.0
	cloud.spark_container = container
	container.add_child(cloud)

	var spawned_sparks: Array[LightningSpark] = []
	cloud.spark_spawned.connect(func(sp: LightningSpark) -> void:
		spawned_sparks.append(sp)
	)

	var hazard_types: Array[StringName] = []
	var h_cb: Callable = func(htype: StringName, _target: Node, _pos: Vector2) -> void:
		hazard_types.append(htype)
	EventBus.hazard_triggered.connect(h_cb)

	cloud.force_start_telegraph()
	assert_true(cloud.is_telegraphing(), "Cloud should enter telegraph state immediately")

	# Halfway through 1.2s telegraph (~0.6s @ 60Hz)
	await wait_physics_frames(36)
	assert_true(cloud.is_telegraphing(), "Cloud should still be telegraphing at 0.6s")
	assert_eq(spawned_sparks.size(), 0, "No spark should spawn before telegraph completes")

	# Complete the 1.2s telegraph (~0.7s more)
	await wait_physics_frames(44)
	assert_false(cloud.is_telegraphing(), "Cloud should finish telegraph after 1.2s")
	assert_eq(spawned_sparks.size(), 1, "Cloud should spawn 1 LightningSpark after telegraph")
	assert_eq(cloud.get_active_spark_count(), 1, "Active spark count should be 1")
	assert_true(hazard_types.has(&"lightning_spark"), "EventBus.hazard_triggered should emit lightning_spark")

	var first_spark: LightningSpark = spawned_sparks[0]
	var expected_dir: Vector2 = (player.global_position - Vector2(200.0, 74.0)).normalized()
	var actual_dir: Vector2 = first_spark.velocity.normalized()
	assert_gt(actual_dir.dot(expected_dir), 0.98, "Spark should be aimed initially toward nearest alive player")
	assert_almost_eq(first_spark.velocity.length(), 115.0, 0.5, "Spark speed should match spark_speed")

	# Enforce max_active_sparks cap (cap = 2)
	cloud.telegraph_duration_sec = 0.2
	cloud.force_start_telegraph()
	await wait_physics_frames(18)
	assert_eq(cloud.get_active_spark_count(), 2, "Second spark should spawn up to max_active_sparks")

	cloud.force_start_telegraph()
	await wait_physics_frames(18)
	assert_eq(cloud.get_active_spark_count(), 2, "Cloud must enforce max_active_sparks cap")
	assert_eq(spawned_sparks.size(), 2, "No 3rd spark should spawn while at cap")

	# Freed sparks are pruned cleanly
	first_spark.queue_free()
	await wait_physics_frames(3)
	assert_eq(cloud.get_active_spark_count(), 1, "Freed spark should be pruned from active count")

	EventBus.hazard_triggered.disconnect(h_cb)


func test_lightning_spark_constant_speed_and_bounces_off_bounds_and_platform() -> void:
	var spark_scene: PackedScene = load("res://src/entities/hazards/lightning_spark.tscn") as PackedScene
	assert_not_null(spark_scene, "lightning_spark.tscn should load")

	var spark: LightningSpark = spark_scene.instantiate() as LightningSpark
	add_child_autofree(spark)
	spark.max_lifetime_sec = 30.0
	spark.global_position = Vector2(626.0, 120.0)
	spark.launch(Vector2(1.0, 0.25), 120.0)

	# 1. Right wall bounce
	await wait_physics_frames(8)
	assert_lt(spark.velocity.x, 0.0, "Spark should bounce off right arena wall")
	assert_almost_eq(spark.velocity.length(), 120.0, 0.5, "Spark must maintain constant speed after wall bounce")
	var bounces_after_wall: int = spark.get_bounce_count()
	assert_gte(bounces_after_wall, 1, "Bounce count should increment on wall bounce")

	# 2. Ceiling bounce
	spark.global_position = Vector2(300.0, 10.0)
	spark.launch(Vector2(0.2, -1.0), 120.0)
	await wait_physics_frames(8)
	assert_gt(spark.velocity.y, 0.0, "Spark should bounce off ceiling")
	assert_almost_eq(spark.velocity.length(), 120.0, 0.5, "Spark must maintain constant speed after ceiling bounce")
	var bounces_after_ceiling: int = spark.get_bounce_count()
	assert_gt(bounces_after_ceiling, bounces_after_wall, "Bounce count should increment on ceiling bounce")

	# 3. Water surface bound bounce (y = 330)
	spark.global_position = Vector2(300.0, 326.0)
	spark.launch(Vector2(0.2, 1.0), 120.0)
	await wait_physics_frames(8)
	assert_lt(spark.velocity.y, 0.0, "Spark should bounce off water surface bound")
	assert_almost_eq(spark.velocity.length(), 120.0, 0.5, "Spark must maintain constant speed after water bounce")
	var bounces_after_water: int = spark.get_bounce_count()
	assert_gt(bounces_after_water, bounces_after_ceiling, "Bounce count should increment on water bounce")

	# 4. World platform bounce (Layer 1 StaticBody2D)
	var platform: StaticBody2D = StaticBody2D.new()
	platform.position = Vector2(320.0, 210.0)
	platform.collision_layer = 1
	platform.collision_mask = 0
	var p_shape: CollisionShape2D = CollisionShape2D.new()
	var p_rect: RectangleShape2D = RectangleShape2D.new()
	p_rect.size = Vector2(140.0, 16.0)
	p_shape.shape = p_rect
	platform.add_child(p_shape)
	add_child_autofree(platform)
	await wait_physics_frames(2)

	spark.global_position = Vector2(320.0, 186.0)
	spark.launch(Vector2(0.15, 1.0), 120.0)
	await wait_physics_frames(12)
	assert_lt(spark.velocity.y, 0.0, "Spark should bounce upward off world platform")
	assert_almost_eq(spark.velocity.length(), 120.0, 0.5, "Spark must maintain constant speed after platform bounce")
	assert_gt(spark.get_bounce_count(), bounces_after_water, "Bounce count should increment on platform bounce")


func test_lightning_spark_pops_player_balloon_via_real_physics() -> void:
	var player_scene: PackedScene = load("res://src/entities/player/player.tscn") as PackedScene
	var spark_scene: PackedScene = load("res://src/entities/hazards/lightning_spark.tscn") as PackedScene

	var player: Player = player_scene.instantiate() as Player
	add_child_autofree(player)
	player.set_physics_process(false)
	player.reset_for_spawn(Vector2(300.0, 200.0), false)

	var spark: LightningSpark = spark_scene.instantiate() as LightningSpark
	spark.global_position = Vector2(262.0, 200.0)
	add_child_autofree(spark)
	spark.launch(Vector2.RIGHT, 180.0)

	var pop_events: Array[int] = []
	var pop_cb: Callable = func(_victim: Node, _attacker: Node, remaining: int) -> void:
		pop_events.append(remaining)
	EventBus.balloon_popped.connect(pop_cb)

	await wait_physics_frames(20)
	EventBus.balloon_popped.disconnect(pop_cb)

	var hurtbox: BalloonHurtbox = player.get_node("BalloonHurtbox") as BalloonHurtbox
	assert_eq(pop_events.size(), 1, "LightningSpark should pop exactly 1 player balloon on contact")
	assert_eq(player.balloon_count, 1, "Player should drop from 2 to 1 balloon")
	assert_eq(hurtbox.current_balloons, 1, "Player hurtbox should drop to 1 balloon")
	assert_lt(spark.velocity.x, 0.0, "Spark should bounce away from player after hitting")
	assert_false(player.is_dead, "Player with 1 remaining balloon should still be alive")


func test_water_zone_giant_fish_fsm_telegraph_lunge_catch_and_idle() -> void:
	var water_scene: PackedScene = load("res://src/entities/hazards/water_zone.tscn") as PackedScene
	var player_scene: PackedScene = load("res://src/entities/player/player.tscn") as PackedScene

	var water: WaterZone = water_scene.instantiate() as WaterZone
	add_child_autofree(water)

	var player: Player = player_scene.instantiate() as Player
	add_child_autofree(player)
	player.set_physics_process(false)
	player.reset_for_spawn(Vector2(320.0, 310.0), false)

	var hazard_types: Array[StringName] = []
	var h_cb: Callable = func(htype: StringName, _target: Node, _pos: Vector2) -> void:
		hazard_types.append(htype)
	EventBus.hazard_triggered.connect(h_cb)

	var death_causes: Array[String] = []
	var d_cb: Callable = func(_p: Node, cause: String) -> void:
		death_causes.append(cause)
	EventBus.player_died.connect(d_cb)

	assert_eq(water.get_fish_phase(), WaterZone.FishPhase.IDLE, "Fish should start IDLE")

	# Wait past default 1.2s dwell time (~78 frames @ 60Hz)
	await wait_physics_frames(78)
	assert_eq(water.get_fish_phase(), WaterZone.FishPhase.TELEGRAPH, "Fish should enter TELEGRAPH after 1.2s dwell")
	assert_true(hazard_types.has(&"giant_fish"), "EventBus.hazard_triggered should emit giant_fish on telegraph")
	assert_false(player.is_dead, "Player must not be killed during telegraph")

	# Wait past 0.45s telegraph (~29 frames @ 60Hz) into LUNGE
	await wait_physics_frames(29)
	assert_eq(water.get_fish_phase(), WaterZone.FishPhase.LUNGE, "Fish should transition TELEGRAPH -> LUNGE after 0.45s")

	# Wait through apex (>= 0.45 of 0.55s lunge, ~20 frames)
	await wait_physics_frames(20)
	assert_true(player.is_dead, "Hovering player within bite zone should be caught at lunge apex")
	assert_eq(death_causes.size(), 1, "Player should die exactly once from giant fish catch")

	# Wait for re-entry to finish (~20 frames)
	await wait_physics_frames(20)
	assert_eq(water.get_fish_phase(), WaterZone.FishPhase.IDLE, "Fish should return to IDLE after lunge re-entry")
	assert_gt(water.get_active_splash_count(), 0, "Re-entry should spawn splash droplets")

	EventBus.hazard_triggered.disconnect(h_cb)
	EventBus.player_died.disconnect(d_cb)


func test_water_zone_giant_fish_misses_when_target_escapes_bite_radius() -> void:
	var water_scene: PackedScene = load("res://src/entities/hazards/water_zone.tscn") as PackedScene
	var player_scene: PackedScene = load("res://src/entities/player/player.tscn") as PackedScene

	var water: WaterZone = water_scene.instantiate() as WaterZone
	water.fish_trigger_time = 0.45
	add_child_autofree(water)

	var player: Player = player_scene.instantiate() as Player
	add_child_autofree(player)
	player.set_physics_process(false)
	player.reset_for_spawn(Vector2(300.0, 310.0), false)

	# Trigger TELEGRAPH locked around x = 300 (~0.50s @ 60Hz)
	await wait_physics_frames(30)
	assert_eq(water.get_fish_phase(), WaterZone.FishPhase.TELEGRAPH, "Fish should enter TELEGRAPH")

	# Dodge laterally outside the 38px horizontal bite radius (still inside FishHoverArea)
	player.global_position = Vector2(410.0, 310.0)

	# Wait through full 0.45s telegraph + 0.55s lunge (~1.05s @ 60Hz)
	await wait_physics_frames(64)
	assert_false(player.is_dead, "Player who dodged outside bite radius should survive the lunge")
	assert_eq(water.get_fish_phase(), WaterZone.FishPhase.IDLE, "Fish should return to IDLE after missed lunge")


func test_water_zone_static_surface_zero_idle_redraws() -> void:
	var water_scene: PackedScene = load("res://src/entities/hazards/water_zone.tscn") as PackedScene
	var water: WaterZone = water_scene.instantiate() as WaterZone
	add_child_autofree(water)

	await wait_process_frames(2)
	var fx_layer: Node2D = water.get_fish_fx_layer()
	assert_not_null(fx_layer, "WaterZone should create FishFxLayer")
	assert_false(fx_layer.visible, "FishFxLayer must stay hidden while IDLE")
	assert_false(fx_layer.is_processing(), "FishFxLayer must not run _process() in IDLE")

	var wave_bands: Array[Node2D] = water.get_wave_band_layers()
	assert_eq(wave_bands.size(), 2, "WaterZone should create 2 periodic wave band layers")

	var draws_before: int = water.get_static_water_draw_count()
	var wave_draws_before: int = water.get_wave_draw_count()
	assert_gte(draws_before, 1, "Static water base should draw once on ready")
	assert_eq(wave_draws_before, 2, "Each wave band should draw once initially")

	var back_x_before: float = wave_bands[0].position.x
	var fore_x_before: float = wave_bands[1].position.x
	for _i: int in range(6):
		water._process(0.1)
	await wait_physics_frames(12)
	await wait_process_frames(2)

	assert_ne(wave_bands[0].position.x, back_x_before, "Back wave band must animate via position.x")
	assert_ne(wave_bands[1].position.x, fore_x_before, "Foreground wave band must animate via position.x")
	assert_lt(wave_bands[0].position.x, 0.0, "Back wave band should drift left within (-WAVE_PERIOD, 0]")
	assert_gt(wave_bands[1].position.x, 0.0, "Foreground wave band should drift right within [0, WAVE_PERIOD)")
	assert_lte(absf(wave_bands[0].position.y), 1.6, "Back wave bobbing stays subtle")
	assert_lte(absf(wave_bands[1].position.y), 1.6, "Foreground wave bobbing stays subtle")
	assert_eq(water.get_static_water_draw_count(), draws_before, "Static water base must not redraw during IDLE")
	assert_eq(water.get_wave_draw_count(), wave_draws_before, "Wave bands must animate by transform with zero redraws")
	assert_false(fx_layer.visible, "FishFxLayer must remain hidden while IDLE")
	assert_false(fx_layer.is_processing(), "FishFxLayer must remain non-processing while IDLE")


func test_storm_cloud_and_spark_zero_per_frame_redraws() -> void:
	var cloud_scene: PackedScene = load("res://src/entities/hazards/storm_cloud.tscn") as PackedScene
	var spark_scene: PackedScene = load("res://src/entities/hazards/lightning_spark.tscn") as PackedScene

	var cloud: StormCloud = cloud_scene.instantiate() as StormCloud
	cloud.spawn_interval_sec = 99.0
	add_child_autofree(cloud)

	var spark: LightningSpark = spark_scene.instantiate() as LightningSpark
	spark.global_position = Vector2(300.0, 180.0)
	add_child_autofree(spark)
	spark.launch(Vector2(1.0, 0.3), 90.0)

	await wait_process_frames(2)
	var cloud_draws: int = cloud.get_visual_draw_count()
	var spark_draws: int = spark.get_visual_draw_count()
	assert_gte(cloud_draws, 1, "StormCloud should draw static layers once")
	assert_gte(spark_draws, 2, "LightningSpark should draw static star layers once")

	await wait_physics_frames(12)
	await wait_process_frames(2)
	assert_eq(cloud.get_visual_draw_count(), cloud_draws, "StormCloud must not redraw per frame")
	assert_eq(spark.get_visual_draw_count(), spark_draws, "LightningSpark must not redraw per frame")
