extends GutTest


func test_level_catalog_has_six_distinct_valid_levels() -> void:
	var levels: Array[LevelDefinition] = LevelCatalog.get_all_levels()
	assert_eq(levels.size(), 6, "LevelCatalog should define exactly 6 levels")

	var seen_names: Dictionary = {}
	var seen_themes: Dictionary = {}
	var levels_with_flippers: int = 0
	var arena_bounds: Rect2 = Rect2(0.0, 0.0, 640.0, 360.0)

	for i: int in range(levels.size()):
		var lvl: LevelDefinition = levels[i]
		assert_not_null(lvl, "Level %d should not be null" % i)
		assert_gt(lvl.level_name.length(), 0, "Level %d should have a non-empty name" % i)
		assert_false(seen_names.has(lvl.level_name), "Level name '%s' should be unique" % lvl.level_name)
		seen_names[lvl.level_name] = true
		seen_themes[lvl.atmosphere_theme] = true

		assert_gt(lvl.platforms.size(), 0, "Level '%s' should have platforms" % lvl.level_name)
		for rect: Rect2 in lvl.platforms:
			assert_gt(rect.size.x, 0.0, "Platform width must be positive")
			assert_gt(rect.size.y, 0.0, "Platform height must be positive")
			assert_true(
				arena_bounds.encloses(rect),
				"Platform %s in '%s' must fit inside 640x360" % [str(rect), lvl.level_name]
			)
			assert_lt(rect.position.y, 336.0, "Platform top in '%s' must sit above water surface" % lvl.level_name)

		assert_true(
			arena_bounds.has_point(lvl.player_spawn),
			"Player spawn in '%s' must be inside 640x360" % lvl.level_name
		)
		assert_lt(lvl.player_spawn.y, 336.0, "Player spawn must be above water surface")

		assert_gt(lvl.enemy_spawns.size(), 0, "Level '%s' must have enemy spawns" % lvl.level_name)
		assert_eq(
			lvl.enemy_spawns.size(),
			lvl.enemy_tiers.size(),
			"Enemy spawns and tiers count should match in '%s'" % lvl.level_name
		)
		for pos: Vector2 in lvl.enemy_spawns:
			assert_true(arena_bounds.has_point(pos), "Enemy spawn must be inside 640x360")
			assert_lt(pos.y, 336.0, "Enemy spawn must be above water surface")
		for tier_id: int in lvl.enemy_tiers:
			assert_true(tier_id >= 1 and tier_id <= 3, "Enemy tier must be in 1..3")

		if lvl.flipper_positions.size() > 0:
			levels_with_flippers += 1
			for fpos: Vector2 in lvl.flipper_positions:
				assert_true(arena_bounds.has_point(fpos), "Flipper position must be inside 640x360")
				assert_lt(fpos.y, 320.0, "Flipper must be well above water")

	assert_eq(levels[0].enemy_spawns.size(), 3, "Wave 1 level should spawn 3 enemies")
	assert_gte(seen_themes.size(), 4, "Levels should span at least 4 atmosphere themes (day/sunset/night/storm)")
	assert_gte(levels_with_flippers, 2, "At least 2 levels should feature spinning flippers")


func test_enemy_tier_presets_increase_difficulty_strictly() -> void:
	var t1: FlightConfig = load("res://src/resources/presets/enemy_tier1.tres") as FlightConfig
	var t2: FlightConfig = load("res://src/resources/presets/enemy_tier2.tres") as FlightConfig
	var t3: FlightConfig = load("res://src/resources/presets/enemy_tier3.tres") as FlightConfig

	assert_not_null(t1, "enemy_tier1.tres should load as FlightConfig")
	assert_not_null(t2, "enemy_tier2.tres should load as FlightConfig")
	assert_not_null(t3, "enemy_tier3.tres should load as FlightConfig")

	assert_lt(t1.max_horizontal_speed_one, t2.max_horizontal_speed_one, "Tier 2 must be faster than Tier 1")
	assert_lt(t2.max_horizontal_speed_one, t3.max_horizontal_speed_one, "Tier 3 must be faster than Tier 2")

	assert_lt(t1.air_horizontal_accel, t2.air_horizontal_accel, "Tier 2 must accelerate faster than Tier 1")
	assert_lt(t2.air_horizontal_accel, t3.air_horizontal_accel, "Tier 3 must accelerate faster than Tier 2")

	assert_gt(t1.inflate_duration_sec, t2.inflate_duration_sec, "Tier 2 must inflate faster than Tier 1")
	assert_gt(t2.inflate_duration_sec, t3.inflate_duration_sec, "Tier 3 must inflate faster than Tier 2")

	assert_gt(t1.landed_reinflate_delay_sec, t2.landed_reinflate_delay_sec, "Tier 2 must reinflate sooner than Tier 1")
	assert_gt(t2.landed_reinflate_delay_sec, t3.landed_reinflate_delay_sec, "Tier 3 must reinflate sooner than Tier 2")

	assert_gt(t1.ai_flap_interval_sec, t2.ai_flap_interval_sec, "Tier 2 must flap more frequently than Tier 1")
	assert_gt(t2.ai_flap_interval_sec, t3.ai_flap_interval_sec, "Tier 3 must flap more frequently than Tier 2")


func test_wave_rotation_and_infinite_loop_escalation() -> void:
	var first_six_names: Array[String] = []
	for w: int in range(1, 7):
		var lvl: LevelDefinition = LevelCatalog.get_level_for_wave(w)
		assert_false(first_six_names.has(lvl.level_name), "Wave %d should map to a distinct level" % w)
		first_six_names.append(lvl.level_name)

	# Wave 7 cycles back to Wave 1's level, Wave 8 to Wave 2's level
	assert_eq(LevelCatalog.get_level_for_wave(7).level_name, first_six_names[0], "Wave 7 should cycle to level 1")
	assert_eq(LevelCatalog.get_level_for_wave(8).level_name, first_six_names[1], "Wave 8 should cycle to level 2")
	assert_eq(LevelCatalog.get_level_for_wave(13).level_name, first_six_names[0], "Wave 13 should cycle to level 1")

	var wave1_spawns: Array[Vector2] = LevelCatalog.get_wave_enemy_spawns(1)
	var wave7_spawns: Array[Vector2] = LevelCatalog.get_wave_enemy_spawns(7)
	var wave13_spawns: Array[Vector2] = LevelCatalog.get_wave_enemy_spawns(13)
	assert_gt(wave7_spawns.size(), wave1_spawns.size(), "Loop 1 (Wave 7) should add extra enemy spawn(s)")
	assert_gte(wave13_spawns.size(), wave7_spawns.size(), "Loop 2 (Wave 13) should have >= Loop 1 enemies")

	var wave1_tiers: Array[int] = LevelCatalog.get_wave_enemy_tiers(1)
	var wave7_tiers: Array[int] = LevelCatalog.get_wave_enemy_tiers(7)
	var wave13_tiers: Array[int] = LevelCatalog.get_wave_enemy_tiers(13)
	assert_eq(wave1_tiers[0], 1, "Wave 1 base enemies start at tier 1")
	assert_gt(wave7_tiers[0], wave1_tiers[0], "Wave 7 escalates enemy tier above Wave 1")
	assert_eq(wave13_tiers[0], 3, "Wave 13 escalates base tier to max tier 3")


func test_flipper_bumper_bounces_character_body() -> void:
	var bumper: FlipperBumper = FlipperBumper.new()
	bumper.position = Vector2(320.0, 180.0)
	add_child_autofree(bumper)

	assert_eq(bumper.collision_layer, 64, "FlipperBumper must be on hazards layer (64)")
	assert_eq(bumper.collision_mask, 18, "FlipperBumper must mask player_body (2) + enemy_body (16) = 18")

	var body: CharacterBody2D = CharacterBody2D.new()
	body.position = Vector2(335.0, 180.0)
	body.velocity = Vector2(-20.0, 0.0)
	add_child_autofree(body)
	await get_tree().physics_frame

	var bounced_entities: Array[Node] = []
	var bounce_cb: Callable = func(entity: Node, _other: Node, _pos: Vector2) -> void:
		bounced_entities.append(entity)
	if EventBus.has_signal("body_bounced"):
		EventBus.connect("body_bounced", bounce_cb)

	var bounced: bool = bumper.bounce_body(body)
	if EventBus.has_signal("body_bounced"):
		EventBus.disconnect("body_bounced", bounce_cb)
		assert_eq(bounced_entities.size(), 1, "FlipperBumper should emit EventBus.body_bounced once")

	assert_true(bounced, "FlipperBumper should bounce a CharacterBody2D")
	assert_gte(body.velocity.length(), 170.0, "FlipperBumper bounce speed should be at least 170")
	assert_gt(body.velocity.x, 0.0, "FlipperBumper should push body away from center")
	assert_gt(bumper.get_spin_speed(), bumper.idle_spin_speed, "FlipperBumper should spin fast after hit")

	# Immediate second call should be gated by cooldown
	var bounced_again: bool = bumper.bounce_body(body)
	assert_false(bounced_again, "FlipperBumper should respect per-body bounce cooldown")


func test_classic_arena_wave_transitions_update_platforms_flippers_and_hud() -> void:
	var arena_scene: PackedScene = load("res://src/modes/classic_arena/classic_arena.tscn") as PackedScene
	assert_not_null(arena_scene, "classic_arena.tscn should load")

	var arena: ClassicArena = arena_scene.instantiate() as ClassicArena
	add_child_autofree(arena)
	await get_tree().physics_frame

	# Wave 1: Skyline Classic
	var lvl1: LevelDefinition = arena.get_current_level()
	assert_not_null(lvl1)
	assert_eq(lvl1.level_name, "Skyline Classic")
	assert_eq(arena.get_dynamic_platforms().size(), lvl1.platforms.size())
	assert_eq(arena.get_active_flippers().size(), 0)
	assert_not_null(arena.get_node_or_null("Platforms/Ceiling"), "Ceiling collider must remain intact")
	if ResourceLoader.exists("res://src/systems/vfx_manager.gd"):
		assert_not_null(arena.get_node_or_null("VFXManager"), "ClassicArena should attach VFXManager")
	if ResourceLoader.exists("res://src/systems/sfx_synthesizer.gd"):
		assert_not_null(arena.get_node_or_null("SFXSynthesizer"), "ClassicArena should attach SFXSynthesizer")
	assert_eq(arena.get_hud().get_banner_text(), "WAVE 1 - Skyline Classic")
	assert_eq(arena.get_hud().get_level_name_text(), "SKYLINE CLASSIC")
	assert_eq(get_tree().get_nodes_in_group("enemies").size(), 3)

	# Wave 2: Sunset Arch
	arena.load_wave_for_test(2)
	await get_tree().physics_frame
	var lvl2: LevelDefinition = arena.get_current_level()
	assert_eq(lvl2.level_name, "Sunset Arch")
	assert_eq(arena.get_dynamic_platforms().size(), lvl2.platforms.size())
	assert_eq(arena.get_active_flippers().size(), 0)
	assert_eq(arena.get_hud().get_banner_text(), "WAVE 2 - Sunset Arch")
	assert_eq(arena.get_hud().get_level_name_text(), "SUNSET ARCH")

	# Wave 3: Starlight Twin Towers (with 1 spinning flipper & 4 enemies)
	arena.load_wave_for_test(3)
	await get_tree().physics_frame
	var lvl3: LevelDefinition = arena.get_current_level()
	assert_eq(lvl3.level_name, "Starlight Twin Towers")
	assert_eq(arena.get_dynamic_platforms().size(), lvl3.platforms.size())
	assert_eq(arena.get_active_flippers().size(), 1)
	assert_eq(arena.get_hud().get_banner_text(), "WAVE 3 - Starlight Twin Towers")
	assert_eq(get_tree().get_nodes_in_group("enemies").size(), 4)
	assert_not_null(arena.get_node_or_null("Platforms/Ceiling"), "Ceiling must persist across wave transitions")

	# Wave 5: Thunder Alley (2 flippers & 5 enemies including Tier 3)
	arena.load_wave_for_test(5)
	await get_tree().physics_frame
	assert_eq(arena.get_current_level().level_name, "Thunder Alley")
	assert_eq(arena.get_active_flippers().size(), 2)
	assert_eq(get_tree().get_nodes_in_group("enemies").size(), 5)
	assert_eq(arena.get_hud().get_banner_text(), "WAVE 5 - Thunder Alley")

	# Wave 7: Cycles back to Skyline Classic with escalated tiers and extra enemy
	arena.load_wave_for_test(7)
	await get_tree().physics_frame
	assert_eq(arena.get_current_level().level_name, "Skyline Classic")
	assert_eq(arena.get_hud().get_banner_text(), "WAVE 7 - Skyline Classic")
	var wave7_enemies: Array[Node] = get_tree().get_nodes_in_group("enemies")
	assert_gt(wave7_enemies.size(), 3, "Wave 7 should spawn escalated enemy count")
	var tier2_cfg: FlightConfig = LevelCatalog.get_tier_config(2)
	var first_enemy: Enemy = wave7_enemies[0] as Enemy
	assert_gte(
		first_enemy.flight_config.max_horizontal_speed_one,
		tier2_cfg.max_horizontal_speed_one,
		"Wave 7 enemies should use escalated tier preset"
	)
